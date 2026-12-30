import { readFileSync, readdirSync, existsSync, type Dirent } from 'node:fs'
import { join } from 'node:path'
import ts from 'typescript'

export type LibraryPropKind = 'design' | 'content'

export interface LibraryProp {
  name: string
  required: boolean
  kind: LibraryPropKind
  options?: string[]
}

export interface LibraryComponent {
  /** Nazwa wyeksportowanego komponentu, np. "Card". */
  name: string
  /** Ścieżka importu, np. "@design-system/card" (z package.json). */
  importPath: string
  /** Nazwa katalogu (kebab-case), np. "card". */
  folder: string
  props: LibraryProp[]
}

export type LibraryIndex = Map<string, LibraryComponent>

function normalize(name: string): string {
  return name.trim().toLowerCase().replace(/[\s_-]+/g, '')
}

function toCamelCase(name: string): string {
  const cleaned = name.replace(/[^a-zA-Z0-9]+/g, ' ').trim()
  const parts = cleaned.split(' ').filter(Boolean)
  return parts
    .map((part, i) => (i === 0 ? part.toLowerCase() : part.charAt(0).toUpperCase() + part.slice(1).toLowerCase()))
    .join('')
}

export function toPascalCase(name: string): string {
  const camel = toCamelCase(name)
  if (!camel) return ''
  const pascal = camel.charAt(0).toUpperCase() + camel.slice(1)
  return /^[0-9]/.test(pascal) ? `C${pascal}` : pascal
}

let cache: { path: string; index: LibraryIndex } | undefined

/** Skanuje katalog z pakietami komponentów. Wynik cache'owany w pamięci procesu per ścieżka. */
export function scanLibrary(libPath: string): LibraryIndex {
  if (cache && cache.path === libPath) return cache.index

  const index: LibraryIndex = new Map()
  const entries = readdirSync(libPath, { withFileTypes: true })

  for (const entry of entries) {
    if (!entry.isDirectory()) continue
    const folder = entry.name
    const pkgDir = join(libPath, folder)
    try {
      const components = scanComponentPackage(pkgDir, folder)
      for (const component of components) {
        index.set(normalize(component.name), component)
      }
      // nazwę folderu jako klucz dodajemy tylko gdy pakiet eksportuje jeden, jednoznaczny komponent —
      // przy wielu nazwanych eksportach (np. card-wrappers: CardWrapper + CardContainer) byłoby to niejednoznaczne
      if (components.length === 1) {
        index.set(normalize(folder), components[0])
      }
    } catch {
      // pomiń pakiety, których nie da się bezpiecznie sparsować (np. brak index.ts/package.json)
    }
  }

  cache = { path: libPath, index }
  return index
}

/**
 * Skanuje pakiet komponentów. Wiele pakietów w tej bibliotece eksportuje więcej niż jeden komponent
 * przez named exports (np. `card-wrappers` -> CardWrapper + CardContainer, brak default exportu) —
 * dlatego zwracamy tablicę, nie pojedynczy komponent.
 */
function scanComponentPackage(pkgDir: string, folder: string): LibraryComponent[] {
  const pkgJsonPath = join(pkgDir, 'package.json')
  const indexPath = join(pkgDir, 'index.ts')
  if (!existsSync(pkgJsonPath) || !existsSync(indexPath)) return []

  const pkgJson = JSON.parse(readFileSync(pkgJsonPath, 'utf8')) as { name?: string }
  const importPath = pkgJson.name
  if (!importPath) return []

  const files = collectTsFiles(join(pkgDir, 'src'))
  const defaultExportName = findDefaultExportName(indexPath)

  const componentNames = new Set<string>(findNamedComponentExports(files))
  if (defaultExportName) componentNames.add(defaultExportName)
  if (componentNames.size === 0) {
    const fallback = toPascalCase(folder)
    if (fallback) componentNames.add(fallback)
  }

  const components: LibraryComponent[] = []
  for (const componentName of componentNames) {
    const propsSource = findPropsInterface(pkgDir, componentName)
    const props = propsSource ? extractProps(propsSource) : []
    components.push({ name: componentName, importPath, folder, props })
  }
  return components
}

/** Znajduje nazwy eksportowanych komponentów (PascalCase const/function, ew. owinięte w forwardRef/memo). */
function findNamedComponentExports(files: string[]): string[] {
  const names = new Set<string>()

  for (const file of files) {
    const sf = parseSourceFile(file)
    sf.forEachChild((node) => {
      if (ts.isVariableStatement(node) && hasExportModifier(node)) {
        for (const decl of node.declarationList.declarations) {
          if (
            ts.isIdentifier(decl.name) &&
            /^[A-Z]/.test(decl.name.text) &&
            decl.initializer &&
            isComponentInitializer(decl.initializer)
          ) {
            names.add(decl.name.text)
          }
        }
      } else if (ts.isFunctionDeclaration(node) && node.name && /^[A-Z]/.test(node.name.text) && hasExportModifier(node)) {
        names.add(node.name.text)
      }
    })
  }

  return [...names]
}

function hasExportModifier(node: ts.Node): boolean {
  const modifiers = ts.canHaveModifiers(node) ? ts.getModifiers(node) : undefined
  return modifiers?.some((m) => m.kind === ts.SyntaxKind.ExportKeyword) ?? false
}

function isComponentInitializer(init: ts.Expression): boolean {
  if (ts.isArrowFunction(init) || ts.isFunctionExpression(init)) return true
  if (ts.isCallExpression(init)) {
    const calleeName = init.expression.getText()
    if (/^(forwardRef|memo|React\.forwardRef|React\.memo)$/.test(calleeName)) return true
  }
  return false
}

/** Znajduje nazwę identyfikatora wyeksportowanego jako `default` w index.ts. */
function findDefaultExportName(indexPath: string): string | undefined {
  const text = readFileSync(indexPath, 'utf8')
  const sf = ts.createSourceFile(indexPath, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS)

  let found: string | undefined
  sf.forEachChild((node) => {
    if (found) return
    if (ts.isExportDeclaration(node) && node.exportClause && ts.isNamedExports(node.exportClause)) {
      for (const spec of node.exportClause.elements) {
        if (spec.name.text === 'default') {
          found = (spec.propertyName ?? spec.name).text
        }
      }
    } else if (ts.isExportAssignment(node) && !node.isExportEquals && ts.isIdentifier(node.expression)) {
      found = node.expression.text
    }
  })
  return found
}

interface PropsSource {
  sf: ts.SourceFile
  node: ts.InterfaceDeclaration | ts.TypeAliasDeclaration
}

function collectTsFiles(dir: string, acc: string[] = []): string[] {
  let entries: Dirent[]
  try {
    entries = readdirSync(dir, { withFileTypes: true }) as Dirent[]
  } catch {
    return acc
  }
  for (const entry of entries) {
    if (entry.name === 'node_modules' || entry.name.startsWith('.')) continue
    if (/^(stories|storybook|tests?|__tests__|__stories__|demo)$/i.test(entry.name)) continue
    const full = join(dir, entry.name)
    if (entry.isDirectory()) {
      collectTsFiles(full, acc)
    } else if (/\.(ts|tsx)$/.test(entry.name) && !/\.(spec|stories|demo|test)\./.test(entry.name)) {
      acc.push(full)
    }
  }
  return acc
}

function parseSourceFile(file: string): ts.SourceFile {
  const text = readFileSync(file, 'utf8')
  return ts.createSourceFile(
    file,
    text,
    ts.ScriptTarget.Latest,
    true,
    file.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
  )
}

function firstParamTypeName(params: ts.NodeArray<ts.ParameterDeclaration>, sf: ts.SourceFile): string | undefined {
  const first = params[0]
  if (!first?.type || !ts.isTypeReferenceNode(first.type)) return undefined
  return first.type.typeName.getText(sf)
}

/** Znajduje nazwę typu propsów bezpośrednio z sygnatury funkcji komponentu (arrow/function o nazwie `componentName`). */
function findPropsTypeNameFromComponent(files: string[], componentName: string): string | undefined {
  for (const file of files) {
    const sf = parseSourceFile(file)
    let typeName: string | undefined

    const visit = (node: ts.Node) => {
      if (typeName) return
      if (ts.isVariableDeclaration(node) && ts.isIdentifier(node.name) && node.name.text === componentName && node.initializer) {
        const init = node.initializer
        if (ts.isArrowFunction(init) || ts.isFunctionExpression(init)) {
          typeName = firstParamTypeName(init.parameters, sf)
        }
      } else if (ts.isFunctionDeclaration(node) && node.name?.text === componentName) {
        typeName = firstParamTypeName(node.parameters, sf)
      }
      if (!typeName) node.forEachChild(visit)
    }
    sf.forEachChild(visit)
    if (typeName) return typeName
  }
  return undefined
}

/** Szuka `interface <target>` / `type <target>` w plikach pakietu (dowolna nazwa, nie musi być eksportowana). */
function findTypeDeclaration(files: string[], target: string): PropsSource | undefined {
  for (const file of files) {
    const sf = parseSourceFile(file)
    let result: ts.InterfaceDeclaration | ts.TypeAliasDeclaration | undefined
    sf.forEachChild((node) => {
      if (result) return
      if (ts.isInterfaceDeclaration(node) && node.name.text === target) result = node
      else if (ts.isTypeAliasDeclaration(node) && node.name.text === target) result = node
    })
    if (result) return { sf, node: result }
  }
  return undefined
}

/**
 * Szuka typu propsów komponentu: najpierw konwencja `<Name>Props`, a jeśli jej brak — nazwa
 * typu wyciągnięta wprost z sygnatury funkcji komponentu (np. `CardVariantProps` dla `Card`).
 */
function findPropsInterface(pkgDir: string, componentName: string): { source: PropsSource; files: string[] } | undefined {
  const files = collectTsFiles(join(pkgDir, 'src'))

  const byConvention = findTypeDeclaration(files, `${componentName}Props`)
  if (byConvention) return { source: byConvention, files }

  const fromSignature = findPropsTypeNameFromComponent(files, componentName)
  if (fromSignature) {
    const found = findTypeDeclaration(files, fromSignature)
    if (found) return { source: found, files }
  }

  return undefined
}

/** Wyciąga propsy, wliczając jeden poziom `interface X extends Y` (spłaszcza pola Y). */
function extractProps({ source, files }: { source: PropsSource; files: string[] }): LibraryProp[] {
  const seen = new Set<string>()
  const props: LibraryProp[] = []
  collectMembers(source, files, seen, props, 0)
  return props
}

function collectMembers(
  { sf, node }: PropsSource,
  files: string[],
  seen: Set<string>,
  out: LibraryProp[],
  depth: number,
): void {
  const members: ts.NodeArray<ts.TypeElement> | undefined = ts.isInterfaceDeclaration(node)
    ? node.members
    : ts.isTypeLiteralNode(node.type)
      ? node.type.members
      : undefined

  if (members) {
    for (const member of members) {
      if (!ts.isPropertySignature(member) || !member.name || !member.type) continue
      const name = member.name.getText(sf)
      if (seen.has(name)) continue
      seen.add(name)
      const required = !member.questionToken
      const { kind, options } = classifyType(member.type, sf)
      out.push({ name, required, kind, options })
    }
  }

  if (depth < 3 && ts.isInterfaceDeclaration(node) && node.heritageClauses) {
    for (const clause of node.heritageClauses) {
      for (const type of clause.types) {
        const parentName = type.expression.getText(sf)
        const parent = findTypeDeclaration(files, parentName)
        if (parent) collectMembers(parent, files, seen, out, depth + 1)
      }
    }
  }
}

/** Heurystyka: prop "designu" (mapowalny 1:1 z wariantu Figmy) vs prop "treści" (dane, poza zasięgiem Figmy). */
function classifyType(type: ts.TypeNode, sf: ts.SourceFile): { kind: LibraryPropKind; options?: string[] } {
  if (type.kind === ts.SyntaxKind.BooleanKeyword) return { kind: 'design' }

  if (ts.isUnionTypeNode(type) && type.types.every((t) => ts.isLiteralTypeNode(t) && ts.isStringLiteral(t.literal))) {
    const options = type.types.map((t) =>
      ((t as ts.LiteralTypeNode).literal as ts.StringLiteral).text,
    )
    return { kind: 'design', options }
  }

  if (ts.isTypeReferenceNode(type)) {
    const refName = type.typeName.getText(sf)
    if (/size|variant/i.test(refName)) return { kind: 'design' }
  }

  return { kind: 'content' }
}
