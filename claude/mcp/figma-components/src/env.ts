import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, resolve } from 'node:path'

/**
 * Ładuje `.env` z korzenia projektu (o poziom wyżej niż ten plik — działa i z `src/`, i z `dist/`).
 * Zero zależności. Nie nadpisuje zmiennych już obecnych w środowisku (systemowe/`--env` mają priorytet).
 * Dzięki temu token trzymamy wyłącznie w `.env`, a serwer i tak go znajdzie niezależnie od cwd.
 */
export function loadDotEnv(): void {
  try {
    const here = dirname(fileURLToPath(import.meta.url)) // .../src lub .../dist
    const envPath = resolve(here, '..', '.env') // .../.env
    const raw = readFileSync(envPath, 'utf8')
    for (const line of raw.split('\n')) {
      const trimmed = line.trim()
      if (!trimmed || trimmed.startsWith('#')) continue
      const eq = trimmed.indexOf('=')
      if (eq === -1) continue
      const key = trimmed.slice(0, eq).trim()
      let val = trimmed.slice(eq + 1).trim()
      if (
        (val.startsWith('"') && val.endsWith('"')) ||
        (val.startsWith("'") && val.endsWith("'"))
      ) {
        val = val.slice(1, -1)
      }
      if (!(key in process.env)) process.env[key] = val
    }
  } catch {
    // brak .env — ok, token może pochodzić ze środowiska systemowego / --env
  }
}

/** Ścieżka do katalogu z komponentami w monorepo (np. .../design-system/packages/components). */
export function getComponentsLibPath(): string {
  const path = process.env.COMPONENTS_LIB_PATH
  if (!path) {
    throw new Error(
      'Brak COMPONENTS_LIB_PATH w środowisku. Ustaw go w .env albo podaj parametr `libPath` przy wywołaniu generate_jsx.',
    )
  }
  return path
}
