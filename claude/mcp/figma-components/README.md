# figma-components: a Figma MCP server

Reads components from a Figma file (structure, props, set values, texts) through the REST API with your personal access
token, and can map them onto the components of a local React library. No Dev Mode or published library needed.

| Tool | What it gives | Needs the library |
|---|---|---|
| `get_node` | any element from a link with `?node-id=`: type, size, props, for an instance its component and the values set on it, texts, children to `depth` (2, at most 5) | |
| `get_component_props` | the props of a component (`VARIANT`, `BOOLEAN`, `TEXT`, `INSTANCE_SWAP`), by node id or name | |
| `list_components` | the component sets and components of a file (reads the whole file) | |
| `generate_jsx` | a `.tsx` of an element, instances mapped onto the library; what has no match becomes `<div data-figma="…">` | yes |

It does not return colors, spacing or a picture: the official Figma MCP server does.

## Setup

1. In Figma: Settings → Security → Personal access tokens → Generate new token, with reading file content only.
2. Create `.env` in this directory (git ignores it; the repo is public):

   ```
   FIGMA_TOKEN=figd_...
   COMPONENTS_LIB_PATH=/absolute/path/to/packages/components
   ```

   The second line is only for `generate_jsx`, which also takes it as `libPath`.
3. Run `./install.sh` (or `.\install.ps1`), or only `npm run setup -- --user` here: it installs the packages, builds
   `dist/` and registers the server in Claude Code for all your projects. The token stays in `.env`. Without a `.env` the
   installers skip the server.

After a change in `src/`: `npm test` (builds, then runs the server against a fake API), and a new Claude session.
`npm run unregister -- --user` takes it out of Claude Code.

## Limits

- Figma counts reads per seat: a View or Collab seat gets about 20 a month in files of any plan, a Dev or Full seat
  10–20 a minute ([rate limits](https://developers.figma.com/docs/rest-api/rate-limits/)). A used up limit is reported as 429.
- A whole page (`CANVAS`) can exceed what Claude accepts: read it with `depth: 1`, then link to one element.
- Children inside an instance (`I1:23;2:1`) cannot be read on their own.
- Names are matched loosely (case, spaces, `-` and `_` ignored, then a part of the name), so a short name can hit the wrong
  component. `mappingFile` is a JSON with your own matches:
  `{"<Figma name>": {"component": "<folder>", "propMap": {"Size": "size"}, "valueMap": {"Small": "small"}}}`.

To build a component that does not exist yet there is the skill `claude/skills/figma-build-component`.
