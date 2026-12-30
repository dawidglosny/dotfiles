// The built server over stdio, as Claude Code runs it, against a fake Figma API: no token and no network needed.
import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, before, test } from 'node:test'
import { fileURLToPath } from 'node:url'

import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'

const instance = {
  id: '1:23',
  name: 'Hero button',
  type: 'INSTANCE',
  componentId: '9:1',
  componentProperties: { 'Label#7:0': { type: 'TEXT', value: 'Save' }, variant: { type: 'VARIANT', value: 'primary' } },
  absoluteBoundingBox: { x: 0, y: 0, width: 120.4, height: 40 },
  children: [{ id: 'I1:23;2:1', name: 'label', type: 'TEXT', characters: 'Save' }],
}
const seen = []
const lib = mkdtempSync(join(tmpdir(), 'figma-lib-'))
let api, client

before(async () => {
  mkdirSync(join(lib, 'button', 'src'), { recursive: true })
  writeFileSync(join(lib, 'button', 'package.json'), '{"name":"@acme/button"}')
  writeFileSync(join(lib, 'button', 'index.ts'), "export { Button } from './src/button'\n")
  writeFileSync(
    join(lib, 'button', 'src', 'button.tsx'),
    "export type ButtonProps = { variant?: 'primary' | 'secondary' }\nexport const Button = (props: ButtonProps) => null\n",
  )
  api = createServer((req, res) => {
    seen.push({ url: req.url, token: req.headers['x-figma-token'] })
    if (req.url.startsWith('/v1/files/LIMIT/')) return res.writeHead(429, { 'retry-after': '172800' }).end('{}')
    res.setHeader('content-type', 'application/json')
    // component names come with each node, as in the real API
    const meta = { components: { '9:1': { name: 'variant=primary', componentSetId: '9:0' } }, componentSets: { '9:0': { name: 'Button' } } }
    res.end(JSON.stringify({ name: 'File', nodes: { '1:23': { document: instance, ...meta } } }))
  })
  await new Promise((done) => api.listen(0, '127.0.0.1', done))
  client = new Client({ name: 'test', version: '1' })
  await client.connect(
    new StdioClientTransport({
      command: process.execPath,
      args: [fileURLToPath(new URL('../dist/index.js', import.meta.url))],
      env: { PATH: process.env.PATH, FIGMA_TOKEN: 'test-token', FIGMA_API_URL: `http://127.0.0.1:${api.address().port}` },
    }),
  )
})
after(async () => {
  await client?.close()
  api?.close()
  rmSync(lib, { recursive: true, force: true })
})

const call = async (name, args) => {
  const result = await client.callTool({ name, arguments: args })
  return { error: result.isError, text: result.content[0].text }
}
const link = (key) => `https://www.figma.com/design/${key}/Name?node-id=1-23&t=x`

test('get_node says which component an instance is, its values and its texts', async () => {
  const node = JSON.parse((await call('get_node', { url: link('ABC') })).text)
  assert.equal(node.component, 'Button')
  assert.deepEqual(node.values, { Label: 'Save', variant: 'primary' })
  assert.deepEqual(node.size, { width: 120, height: 40 })
  assert.equal(node.children[0].text, 'Save')
  assert.deepEqual(seen.at(-1), { url: '/v1/files/ABC/nodes?ids=1%3A23&depth=2', token: 'test-token' })
})

test('a link to a branch reads that branch', async () => {
  await call('get_node', { url: 'https://www.figma.com/design/ABC/branch/XYZ/Name?node-id=1-23' })
  assert.match(seen.at(-1).url, /^\/v1\/files\/XYZ\//)
})

test('generate_jsx uses the component of the library, found by the name of its set', async () => {
  const { text } = await call('generate_jsx', { url: link('ABC'), libPath: lib })
  assert.match(text, /import Button from '@acme\/button'|import \{ Button \} from '@acme\/button'/)
  assert.match(text, /<Button variant="primary" \/>/)
})

test('a used up limit and a link without an element are said plainly', async () => {
  const limit = await call('get_node', { url: link('LIMIT') })
  assert.ok(limit.error)
  assert.match(limit.text, /429.*48 h/)
  const before = seen.length
  assert.ok((await call('get_node', { url: 'https://www.figma.com/design/ABC/Name' })).error)
  assert.equal(seen.length, before)
})
