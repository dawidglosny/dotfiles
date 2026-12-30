#!/usr/bin/env node
// Jeden strzał: instalacja → build → walidacja .env → rejestracja w Claude Code.
// Token NIE trafia do configu Claude — serwer czyta go z .env przy starcie.

import { execSync, spawnSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, resolve } from 'node:path'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const NAME = 'figma-components'

const args = process.argv.slice(2)
const scope = args.includes('--user') ? 'user' : args.includes('--project') ? 'project' : 'local'
const doRemove = args.includes('--remove')

const ok = (m) => console.log(`\x1b[32m✔\x1b[0m ${m}`)
const info = (m) => console.log(`\x1b[36m•\x1b[0m ${m}`)
const fail = (m) => {
  console.error(`\x1b[31m✖\x1b[0m ${m}`)
  process.exit(1)
}

function run(cmd) {
  info(`$ ${cmd}`)
  execSync(cmd, { stdio: 'inherit', cwd: root })
}

function claudeExists() {
  return spawnSync('claude', ['--version'], { stdio: 'ignore', shell: process.platform === 'win32' }).status === 0
}

function readEnvToken() {
  const envPath = resolve(root, '.env')
  if (!existsSync(envPath)) return null
  const line = readFileSync(envPath, 'utf8')
    .split('\n')
    .map((l) => l.trim())
    .find((l) => l.startsWith('FIGMA_TOKEN='))
  if (!line) return null
  return line.slice('FIGMA_TOKEN='.length).trim().replace(/^['"]|['"]$/g, '')
}

// --- tryb odinstalowania ---
if (doRemove) {
  if (!claudeExists()) fail('Nie znaleziono `claude` w PATH.')
  spawnSync('claude', ['mcp', 'remove', NAME, '--scope', scope], { stdio: 'inherit', shell: process.platform === 'win32' })
  ok(`Usunięto "${NAME}" (scope: ${scope}).`)
  process.exit(0)
}

// 1) zależności (zawsze: po `git pull` package-lock.json mógł się zmienić; bez zmian trwa to chwilę)
run('npm install --no-audit --no-fund')

// 2) build
run('npm run build')
const entry = resolve(root, 'dist', 'index.js')
if (!existsSync(entry)) fail(`Build nie utworzył ${entry}.`)
ok(`Zbudowano: ${entry}`)

// 3) token z .env
const token = readEnvToken()
if (!token) {
  fail(
    'Brak FIGMA_TOKEN w .env.\n' +
      `  → utwórz ${resolve(root, '.env')} z linią FIGMA_TOKEN=figd_... (patrz README.md)\n` +
      '    (Settings → Security → Personal access tokens, zaczyna się od "figd_").',
  )
}
if (token.length < 10) fail('FIGMA_TOKEN w .env wygląda na niepełny.')
ok('.env zawiera FIGMA_TOKEN')

// 4) Claude Code na PATH
if (!claudeExists()) {
  fail('Nie znaleziono `claude` w PATH. Zainstaluj Claude Code, otwórz nowy terminal i uruchom ponownie.')
}
ok('Claude Code wykryty')

// 5) rejestracja (idempotentnie: usuń, jeśli istnieje, potem dodaj)
spawnSync('claude', ['mcp', 'remove', NAME, '--scope', scope], {
  stdio: 'ignore',
  shell: process.platform === 'win32',
})
run(`claude mcp add ${NAME} --scope ${scope} -- node "${entry}"`)

ok(`Serwer "${NAME}" zarejestrowany w Claude Code (scope: ${scope}).`)
console.log('')
info('Sprawdź:  claude mcp list      (albo /mcp w sesji)')
info('Token czytany z .env na starcie serwera — nie ma go w configu Claude.')
info('Jak dodałeś w trakcie sesji Claude Code — otwórz nową, żeby podłapał narzędzia.')
