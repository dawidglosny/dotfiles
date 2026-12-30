/** FIGMA_API_URL tylko do testów (fałszywe API). Czytane przy zapytaniu, nie przy starcie. */
const base = () => process.env.FIGMA_API_URL ?? 'https://api.figma.com'

/** Token osobisty (read-only) z env. W konfiguracji MCP przekazujesz go w polu `env`. */
export function getToken(): string {
  const token = process.env.FIGMA_TOKEN
  if (!token) {
    throw new Error('Brak FIGMA_TOKEN w środowisku. Ustaw go w konfiguracji MCP (pole "env").')
  }
  return token
}

/** Akceptuje sam klucz albo pełny URL: /design/:key/… lub /file/:key/… (link do brancha: klucz brancha) */
export function parseFileKey(input: string): string {
  const branch = input.match(/figma\.com\/(?:file|design)\/[A-Za-z0-9]+\/branch\/([A-Za-z0-9]+)/)
  if (branch) return branch[1]
  const m = input.match(/figma\.com\/(?:file|design)\/([A-Za-z0-9]+)/)
  return (m ? m[1] : input).trim()
}

/** Z URL wyciąga `node-id` (dash `1-23`, colon `1:23` albo zakodowany `1%3A23`) i normalizuje do `1:23`. */
export function parseNodeId(input: string): string {
  const decoded = decodeURIComponent(input)
  const fromUrl = decoded.match(/node-id=([0-9]+[:-][0-9]+)/)
  const raw = (fromUrl ? fromUrl[1] : decoded).trim()
  return raw.replace('-', ':')
}

export function looksLikeNodeId(input: string): boolean {
  const decoded = decodeURIComponent(input)
  return /node-id=/.test(decoded) || /^[0-9]+[:-][0-9]+$/.test(decoded.trim())
}

async function figmaGet<T>(path: string): Promise<T> {
  const res = await fetch(`${base()}${path}`, {
    headers: { 'X-Figma-Token': getToken() },
  })
  if (!res.ok) {
    const body = await res.text().catch(() => '')
    if (res.status === 429) {
      const wait = Number(res.headers.get('retry-after'))
      throw new Error(
        'Figma API 429: limit odczytów wyczerpany (miejsce View/Collab ma ich ok. 20 na miesiąc). Nie ponawiaj' +
          (wait > 0 ? `; Figma każe czekać ${wait < 7200 ? `${Math.ceil(wait / 60)} min` : `${Math.ceil(wait / 3600)} h`}` : '') +
          '.',
      )
    }
    throw new Error(`Figma API ${res.status} ${res.statusText}: ${body.slice(0, 300)}`)
  }
  return res.json() as Promise<T>
}

// --- typy (minimalny podzbiór odpowiedzi Figmy) ---

export type ComponentPropertyType = 'VARIANT' | 'BOOLEAN' | 'TEXT' | 'INSTANCE_SWAP'

export interface ComponentPropertyDefinition {
  type: ComponentPropertyType
  defaultValue: string | boolean
  variantOptions?: string[]
  preferredValues?: unknown[]
}

export interface ComponentPropertyValue {
  type: ComponentPropertyType
  value: string | boolean
}

export interface FigmaNode {
  id: string
  name: string
  type: string
  children?: FigmaNode[]
  componentPropertyDefinitions?: Record<string, ComponentPropertyDefinition>
  /** Tylko na INSTANCE: id komponentu źródłowego (COMPONENT albo wariant w COMPONENT_SET). */
  componentId?: string
  /** Tylko na INSTANCE: realne wartości propsów ustawione na tej instancji (nie definicje). */
  componentProperties?: Record<string, ComponentPropertyValue>
  absoluteBoundingBox?: { x: number; y: number; width: number; height: number }
  /** Tylko na TEXT: rzeczywista treść warstwy. */
  characters?: string
}

interface FileResponse {
  name: string
  document: FigmaNode
}

export interface ComponentMeta {
  name: string
  componentSetId?: string
}

export interface ComponentSetMeta {
  name: string
}

export interface NodeMeta {
  components?: Record<string, ComponentMeta>
  componentSets?: Record<string, ComponentSetMeta>
}

/** Nazwy komponentów źródłowych (`components`, `componentSets`) bywają przy węźle albo na górze odpowiedzi: patrz metaOf. */
export interface NodesResponse extends NodeMeta {
  nodes: Record<string, ({ document: FigmaNode } & NodeMeta) | undefined>
}

export function metaOf(data: NodesResponse, id: string): NodeMeta {
  const node = data.nodes[id]
  return {
    components: { ...data.components, ...node?.components },
    componentSets: { ...data.componentSets, ...node?.componentSets },
  }
}

export function getFile(key: string): Promise<FileResponse> {
  return figmaGet<FileResponse>(`/v1/files/${key}`)
}

export function getNodes(key: string, ids: string[], depth?: number): Promise<NodesResponse> {
  const q = ids.map(encodeURIComponent).join(',')
  const d = depth != null ? `&depth=${depth}` : ''
  return figmaGet<NodesResponse>(`/v1/files/${key}/nodes?ids=${q}${d}`)
}

// --- chodzenie po drzewie ---

export interface CollectedComponent {
  id: string
  name: string
  type: 'COMPONENT_SET' | 'COMPONENT'
  hasProps: boolean
}

/**
 * Zbiera COMPONENT_SET-y oraz samodzielne COMPONENT-y (nie te w środku setu).
 * Działa na darmowym koncie — czyta z drzewa pliku, nie wymaga publikacji biblioteki.
 */
export function collectComponents(root: FigmaNode): CollectedComponent[] {
  const out: CollectedComponent[] = []
  const walk = (node: FigmaNode, insideSet: boolean) => {
    if (node.type === 'COMPONENT_SET') {
      out.push({
        id: node.id,
        name: node.name,
        type: 'COMPONENT_SET',
        hasProps: !!node.componentPropertyDefinitions,
      })
    } else if (node.type === 'COMPONENT' && !insideSet) {
      out.push({
        id: node.id,
        name: node.name,
        type: 'COMPONENT',
        hasProps: !!node.componentPropertyDefinitions,
      })
    }
    const nowInsideSet = insideSet || node.type === 'COMPONENT_SET'
    node.children?.forEach((child) => walk(child, nowInsideSet))
  }
  walk(root, false)
  return out
}

/** Szuka komponentu po nazwie (dokładnie, potem po fragmencie). Zwraca pierwszy trafiony węzeł. */
export function findByName(root: FigmaNode, name: string): FigmaNode | undefined {
  const target = name.trim().toLowerCase()
  let exact: FigmaNode | undefined
  let partial: FigmaNode | undefined
  const walk = (node: FigmaNode) => {
    if (node.type === 'COMPONENT_SET' || node.type === 'COMPONENT') {
      const n = node.name.toLowerCase()
      if (n === target && !exact) exact = node
      else if (n.includes(target) && !partial) partial = node
    }
    node.children?.forEach(walk)
  }
  walk(root)
  return exact ?? partial
}

/** Upraszcza definicje propsów do czytelnej listy (obcina sufiks `#123:0` z nazw). */
export function simplifyProps(defs: Record<string, ComponentPropertyDefinition> | undefined) {
  return Object.entries(defs ?? {}).map(([raw, def]) => ({
    name: raw.split('#')[0],
    raw,
    type: def.type,
    default: def.defaultValue,
    options: def.variantOptions,
  }))
}

// --- skrót pojedynczego elementu (dla get_node) ---

export interface NodeSummary {
  id: string
  name: string
  type: string
  size?: { width: number; height: number }
  props?: ReturnType<typeof simplifyProps>
  /** Tylko na INSTANCE: nazwa komponentu źródłowego (zestawu, jeśli to jego wariant). */
  component?: string
  /** Tylko na INSTANCE: wartości propsów ustawione na tej instancji. */
  values?: Record<string, string | boolean>
  /** Tylko na TEXT: treść warstwy. */
  text?: string
  children?: NodeSummary[]
}

/**
 * Skraca dowolny węzeł do czytelnej postaci: typ, wymiary, propsy (jeśli komponent), komponent źródłowy i ustawione
 * wartości (jeśli instancja), treść (jeśli tekst), dzieci do `depth`.
 */
export function summarizeNode(node: FigmaNode, depth = 2, meta: NodeMeta = {}): NodeSummary {
  const summary: NodeSummary = { id: node.id, name: node.name, type: node.type }

  if (node.absoluteBoundingBox) {
    summary.size = {
      width: Math.round(node.absoluteBoundingBox.width),
      height: Math.round(node.absoluteBoundingBox.height),
    }
  }

  const props = node.componentPropertyDefinitions ? simplifyProps(node.componentPropertyDefinitions) : []
  if (props.length) summary.props = props

  const component = resolveMainComponentName(node, meta)
  if (component) summary.component = component
  const values = Object.entries(node.componentProperties ?? {})
  if (values.length) summary.values = Object.fromEntries(values.map(([raw, v]) => [raw.split('#')[0], v.value]))
  if (node.characters) summary.text = node.characters

  if (depth > 0 && node.children?.length) {
    summary.children = node.children.map((child) => summarizeNode(child, depth - 1, meta))
  }

  return summary
}

// --- rozpoznawanie mainComponent dla instancji (do mapowania na bibliotekę) ---

/**
 * Dla node'a typu INSTANCE zwraca nazwę komponentu źródłowego — jeśli komponent należy do
 * COMPONENT_SET, zwraca nazwę zestawu (nie nazwę pojedynczego wariantu, np. "Size=Small, Variant=Overlay").
 * Zwraca undefined jeśli node nie jest instancją albo metadanych zabrakło w odpowiedzi API.
 */
export function resolveMainComponentName(
  node: FigmaNode,
  meta: NodeMeta,
): string | undefined {
  if (node.type !== 'INSTANCE' || !node.componentId) return undefined
  const component = meta.components?.[node.componentId]
  if (!component) return undefined
  if (component.componentSetId) {
    const set = meta.componentSets?.[component.componentSetId]
    if (set) return set.name
  }
  return component.name
}