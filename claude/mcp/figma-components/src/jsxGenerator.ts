import type { ComponentPropertyValue, FigmaNode, NodeMeta } from './figma.js'
import { resolveMainComponentName } from './figma.js'
import type { LibraryComponent, LibraryIndex } from './libraryScan.js'
import { toPascalCase } from './libraryScan.js'
import type { MappingOverrides, ResolvedComponent } from './mapping.js'
import { resolveComponent } from './mapping.js'

interface BuildContext {
  libraryIndex: LibraryIndex
  overrides: MappingOverrides
  fileMeta: NodeMeta
  usedComponents: Map<string, LibraryComponent>
}

function escapeAttr(value: string): string {
  return value.replace(/"/g, '&quot;')
}

function escapeJsxText(value: string): string {
  return value.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n')
}

/** Formatuje realne wartości propsów ustawionych na (niedopasowanej) instancji jako czytelny komentarz JSX. */
function describeComponentProperties(node: FigmaNode): string | undefined {
  const entries = Object.entries(node.componentProperties ?? {})
  if (entries.length === 0) return undefined

  const parts = entries.map(([rawName, propValue]) => {
    const name = rawName.split('#')[0]
    const value = typeof propValue.value === 'boolean' ? propValue.value : `"${propValue.value}"`
    return `${name}=${value}`
  })
  return `Figma (niedopasowana instancja) — aktywne propsy: ${parts.join(', ')}`
}

/** Buduje listę atrybutów JSX dla dopasowanej instancji: mapuje propsy 1:1 (albo przez override), TODO dla brakującej treści. */
function buildProps(node: FigmaNode, resolved: ResolvedComponent): string {
  const attrs: string[] = []
  const handled = new Set<string>()

  for (const [rawName, propValue] of Object.entries(node.componentProperties ?? {})) {
    const figmaPropName = rawName.split('#')[0]
    const mappedName = resolved.propMap[figmaPropName] ?? figmaPropName.charAt(0).toLowerCase() + figmaPropName.slice(1)
    const libraryProp = resolved.library.props.find((p) => p.name === mappedName)
    if (!libraryProp) continue // komponent biblioteczny nie zna takiego propa — pomijamy

    const value = mapValue(propValue, resolved.valueMap)
    attrs.push(formatAttr(mappedName, value))
    handled.add(mappedName)
  }

  for (const prop of resolved.library.props) {
    if (prop.kind === 'content' && prop.required && !handled.has(prop.name)) {
      attrs.push(`${prop.name}={/* TODO: podepnij ${prop.name} — dane treściowe, Figma ich nie dostarcza */ undefined as any}`)
    }
  }

  return attrs.join(' ')
}

function mapValue(propValue: ComponentPropertyValue, valueMap: Record<string, string>): string | boolean {
  if (typeof propValue.value === 'boolean') return propValue.value
  return valueMap[propValue.value] ?? propValue.value
}

function formatAttr(name: string, value: string | boolean): string {
  if (typeof value === 'boolean') return value ? name : `${name}={false}`
  return `${name}="${escapeAttr(value)}"`
}

function buildNode(node: FigmaNode, ctx: BuildContext, indent: string): string {
  let unmatchedInstanceComment: string | undefined

  if (node.type === 'INSTANCE') {
    const mainName = resolveMainComponentName(node, ctx.fileMeta)
    const resolved =
      (mainName && resolveComponent(mainName, ctx.libraryIndex, ctx.overrides)) ??
      resolveComponent(node.name, ctx.libraryIndex, ctx.overrides)

    if (resolved) {
      ctx.usedComponents.set(resolved.library.importPath, resolved.library)
      const props = buildProps(node, resolved)
      return `${indent}<${resolved.library.name}${props ? ' ' + props : ''} />`
    }

    // brak dopasowania w bibliotece — zamiast tracić informację o wariancie, zostawiamy ją jako komentarz,
    // żeby dało się ręcznie odtworzyć komponent bez dodatkowych wywołań get_node/get_component_props
    unmatchedInstanceComment = describeComponentProperties(node)
  }

  const comment = unmatchedInstanceComment ? `${indent}{/* ${unmatchedInstanceComment} */}\n` : ''

  // TEXT bez dzieci: pokaż realną treść warstwy zamiast pustego div-a — to dane przykładowe z Figmy, nie finalna kopia
  if (node.type === 'TEXT' && node.characters) {
    return `${comment}${indent}<div data-figma="${escapeAttr(node.name)}">{'${escapeJsxText(node.characters)}'}</div>`
  }

  const children = node.children ?? []
  if (children.length === 0) {
    return `${comment}${indent}<div data-figma="${escapeAttr(node.name)}" />`
  }
  const inner = children.map((child) => buildNode(child, ctx, indent + '  ')).join('\n')
  return `${comment}${indent}<div data-figma="${escapeAttr(node.name)}">\n${inner}\n${indent}</div>`
}

/** Generuje pełny plik .tsx (importy + funkcja komponentu) z drzewa Figmy zmapowanego na bibliotekę. */
export function generateFile(
  rootNode: FigmaNode,
  fileMeta: NodeMeta,
  libraryIndex: LibraryIndex,
  overrides: MappingOverrides,
): string {
  const ctx: BuildContext = { libraryIndex, overrides, fileMeta, usedComponents: new Map() }
  const body = buildNode(rootNode, ctx, '    ')

  const componentName = toPascalCase(rootNode.name) || 'GeneratedComponent'

  const imports = [...ctx.usedComponents.values()]
    .sort((a, b) => a.importPath.localeCompare(b.importPath))
    .map((c) => `import ${c.name} from '${c.importPath}'`)
    .join('\n')

  return `${imports ? imports + '\n\n' : ''}export function ${componentName}() {\n  return (\n${body}\n  )\n}\n`
}
