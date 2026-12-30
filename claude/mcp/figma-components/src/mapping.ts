import { readFileSync, existsSync } from 'node:fs'

import type { LibraryComponent, LibraryIndex } from './libraryScan.js'

export interface OverrideEntry {
  /** Nazwa/folder komponentu w bibliotece (klucz do LibraryIndex, dopasowywany znormalizowany). */
  component: string
  /** figmaPropName -> reactPropName. */
  propMap?: Record<string, string>
  /** figmaValue -> reactValue (dla wartości stringowych, np. "Small" -> "small"). */
  valueMap?: Record<string, string>
}

/** Klucz: dokładna nazwa węzła/mainComponent z Figmy. */
export type MappingOverrides = Record<string, OverrideEntry>

export function loadOverrides(path?: string): MappingOverrides {
  if (!path || !existsSync(path)) return {}
  try {
    return JSON.parse(readFileSync(path, 'utf8')) as MappingOverrides
  } catch (err) {
    throw new Error(`Nie udało się wczytać pliku mapowania ${path}: ${(err as Error).message}`)
  }
}

export interface ResolvedComponent {
  library: LibraryComponent
  propMap: Record<string, string>
  valueMap: Record<string, string>
}

function normalize(name: string): string {
  return name.trim().toLowerCase().replace(/[\s_-]+/g, '')
}

/** Dopasowuje nazwę z Figmy do komponentu z biblioteki: override -> exact -> częściowe dopasowanie. */
export function resolveComponent(
  figmaName: string,
  libraryIndex: LibraryIndex,
  overrides: MappingOverrides,
): ResolvedComponent | undefined {
  const override = overrides[figmaName]
  if (override) {
    const lib = libraryIndex.get(normalize(override.component))
    if (lib) {
      return { library: lib, propMap: override.propMap ?? {}, valueMap: override.valueMap ?? {} }
    }
  }

  const key = normalize(figmaName)
  if (!key) return undefined

  const exact = libraryIndex.get(key)
  if (exact) return { library: exact, propMap: {}, valueMap: {} }

  for (const [libKey, lib] of libraryIndex) {
    if (libKey.length < 3) continue
    if (libKey.includes(key) || key.includes(libKey)) {
      return { library: lib, propMap: {}, valueMap: {} }
    }
  }

  return undefined
}
