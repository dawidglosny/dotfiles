import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js'
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js'
import { z } from 'zod'

import { loadDotEnv, getComponentsLibPath } from './env.js'
import {
  parseFileKey,
  parseNodeId,
  looksLikeNodeId,
  getFile,
  getNodes,
  metaOf,
  collectComponents,
  findByName,
  simplifyProps,
  summarizeNode,
  type FigmaNode,
} from './figma.js'
import { scanLibrary } from './libraryScan.js'
import { loadOverrides } from './mapping.js'
import { generateFile } from './jsxGenerator.js'

// token z .env (obok projektu) zanim cokolwiek zrobimy
loadDotEnv()

const server = new McpServer({
  name: 'figma-components',
  version: '0.1.0',
})

server.tool(
  'list_components',
  'Wylistuj wszystkie component sets i samodzielne komponenty w pliku Figmy (nazwa + node id).',
  {
    file: z.string().describe('Klucz pliku Figmy albo pełny URL (/design/:key/… lub /file/:key/…).'),
  },
  async ({ file }) => {
    const key = parseFileKey(file)
    const data = await getFile(key)
    const items = collectComponents(data.document)

    if (items.length === 0) {
      return { content: [{ type: 'text', text: `Brak komponentów w pliku "${data.name}".` }] }
    }

    const lines = items.map(
      (i) => `- ${i.name}  [${i.type}]  id=${i.id}${i.hasProps ? '  (ma propsy)' : ''}`,
    )
    return {
      content: [
        { type: 'text', text: `Plik: ${data.name}\nZnaleziono ${items.length}:\n\n${lines.join('\n')}` },
      ],
    }
  },
)

server.tool(
  'get_component_props',
  'Zwróć definicje propsów (VARIANT / BOOLEAN / TEXT / INSTANCE_SWAP) dla komponentu — po node id albo po nazwie.',
  {
    file: z.string().describe('Klucz pliku Figmy albo pełny URL.'),
    component: z
      .string()
      .describe('node id (np. 1:23), URL z ?node-id=… albo nazwa komponentu (np. "CardOverlay").'),
  },
  async ({ file, component }) => {
    const key = parseFileKey(file)

    let node: FigmaNode | undefined

    if (looksLikeNodeId(component)) {
      const id = parseNodeId(component)
      const data = await getNodes(key, [id])
      node = data.nodes[id]?.document
      if (!node) {
        return {
          content: [{ type: 'text', text: `Nie znaleziono węzła o id ${id} w pliku ${key}.` }],
          isError: true,
        }
      }
    } else {
      // traktuj jako nazwę — pobierz plik i wyszukaj
      const data = await getFile(key)
      node = findByName(data.document, component)
      if (!node) {
        return {
          content: [{ type: 'text', text: `Nie znaleziono komponentu o nazwie "${component}".` }],
          isError: true,
        }
      }
    }

    const props = simplifyProps(node.componentPropertyDefinitions)
    const payload = {
      name: node.name,
      id: node.id,
      type: node.type,
      props,
    }

    if (props.length === 0) {
      return {
        content: [
          {
            type: 'text',
            text: `Komponent "${node.name}" (${node.type}, id=${node.id}) nie ma zdefiniowanych propsów.\n(Jeśli spodziewasz się wariantów — sprawdź, czy to COMPONENT_SET, a nie pojedynczy COMPONENT.)`,
          },
        ],
      }
    }

    return { content: [{ type: 'text', text: JSON.stringify(payload, null, 2) }] }
  },
)

server.tool(
  'get_node',
  'Pobierz KONKRETNY element (dowolny node) z URL — nazwa, typ, wymiary, propsy (jeśli to komponent), komponent źródłowy i ustawione wartości (jeśli to instancja), treść tekstów i skrócone drzewo dzieci. Najproście: w Figmie zaznacz warstwę → prawy klik → „Copy link to selection" i wklej ten URL.',
  {
    url: z
      .string()
      .describe('URL z ?node-id=… (np. „Copy link to selection"). Może być zakodowany (%3A).'),
    depth: z
      .number()
      .int()
      .min(0)
      .max(5)
      .optional()
      .describe('Głębokość drzewa dzieci (domyślnie 2; 0 = sam element).'),
  },
  async ({ url, depth }) => {
    if (!looksLikeNodeId(url)) {
      return {
        content: [
          {
            type: 'text',
            text: 'W URL brakuje node-id. W Figmie zaznacz element → prawy klik → „Copy link to selection" i wklej ten link.',
          },
        ],
        isError: true,
      }
    }

    const key = parseFileKey(url)
    const id = parseNodeId(url)
    const d = depth ?? 2

    const data = await getNodes(key, [id], d)
    const node = data.nodes[id]?.document
    if (!node) {
      return {
        content: [{ type: 'text', text: `Nie znaleziono węzła ${id} w pliku ${key}.` }],
        isError: true,
      }
    }

    return { content: [{ type: 'text', text: JSON.stringify(summarizeNode(node, d, metaOf(data, id)), null, 2) }] }
  },
)

server.tool(
  'generate_jsx',
  'Pobierz pełne drzewo elementu z Figmy (URL z ?node-id=…) i wygeneruj plik .tsx, mapując warstwy/instancje na komponenty z biblioteki (skan katalogu z COMPONENTS_LIB_PATH albo parametru `libPath`). Niedopasowane warstwy trafiają jako <div data-figma="…">, brakujące propsy treściowe jako TODO.',
  {
    url: z
      .string()
      .describe('URL z ?node-id=… (np. „Copy link to selection"). Może być zakodowany (%3A).'),
    libPath: z
      .string()
      .optional()
      .describe('Ścieżka do katalogu z komponentami (nadpisuje COMPONENTS_LIB_PATH z .env).'),
    mappingFile: z
      .string()
      .optional()
      .describe('Ścieżka do opcjonalnego pliku JSON z ręcznymi override’ami mapowania nazw/propsów.'),
  },
  async ({ url, libPath, mappingFile }) => {
    if (!looksLikeNodeId(url)) {
      return {
        content: [
          {
            type: 'text',
            text: 'W URL brakuje node-id. W Figmie zaznacz element → prawy klik → „Copy link to selection" i wklej ten link.',
          },
        ],
        isError: true,
      }
    }

    const key = parseFileKey(url)
    const id = parseNodeId(url)

    const data = await getNodes(key, [id])
    const node = data.nodes[id]?.document
    if (!node) {
      return {
        content: [{ type: 'text', text: `Nie znaleziono węzła ${id} w pliku ${key}.` }],
        isError: true,
      }
    }

    let resolvedLibPath: string
    try {
      resolvedLibPath = libPath ?? getComponentsLibPath()
    } catch (err) {
      return { content: [{ type: 'text', text: (err as Error).message }], isError: true }
    }

    let libraryIndex
    try {
      libraryIndex = scanLibrary(resolvedLibPath)
    } catch (err) {
      return {
        content: [
          {
            type: 'text',
            text: `Nie udało się zeskanować biblioteki (${resolvedLibPath}): ${(err as Error).message}`,
          },
        ],
        isError: true,
      }
    }

    let overrides
    try {
      overrides = loadOverrides(mappingFile)
    } catch (err) {
      return { content: [{ type: 'text', text: (err as Error).message }], isError: true }
    }

    const jsx = generateFile(
      node,
      metaOf(data, id),
      libraryIndex,
      overrides,
    )

    return { content: [{ type: 'text', text: jsx }] }
  },
)

const transport = new StdioServerTransport()
await server.connect(transport)