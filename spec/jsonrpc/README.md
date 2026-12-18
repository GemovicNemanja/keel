# JSON-RPC

How an MCP server on standard input and output reads messages, answers them in both protocol eras, offers its tools, and stops; and how it assembles the guidance an agent reads. `KeelMCP` implements it; a server in any language runs the same transcripts.

| File | What it is |
|---|---|
| `README.md` | This contract. |
| [`faults.json`](faults.json) | The fault registry: each fault's JSON-RPC code, message and data. |
| [`faults.schema.json`](faults.schema.json) | The registry's schema, format version 1. |
| [`conformance.json`](conformance.json) | The tools and the guidance of the server under test (Cases, below). |
| [`conformance.schema.json`](conformance.schema.json) | Its schema, format version 1. |
| `fixtures/framing.json` | Byte streams on standard input: line endings, blank lines, a last line without its newline, the line limit. |
| `fixtures/messages.json` | Messages that are not requests a server answers: faults in the message itself, notifications and responses. |
| `fixtures/handshake.json` | The handshake era: `initialize` and its negotiation, `ping`, calls before `initialize`, a second `initialize`. |
| `fixtures/stateless.json` | The stateless era: `server/discover`, what every result carries, the methods the era removed, and the faults in a request's `_meta`. |
| `fixtures/tools.json` | `tools/list` with its annotations, pages and cursors, and `tools/call` with its checks before dispatch and its mirrored result, in both eras. |
| `fixtures/guidance.json` | The guidance document: the orientation, the contents with byte sizes, sections by id, and unknown ids. |

## Transport

- **Lines.** Standard input is a stream of messages, each one line of UTF-8 JSON ended by an LF. A CR before the LF, and spaces and tabs around the message, are JSON whitespace. A line of nothing but spaces, tabs and CRs is ignored.
- **The line limit.** A server reads lines of at most a limit it sets, counting every byte before the LF. A longer line is never parsed, wherever its LF falls: as soon as the server has read one byte more than the limit without an LF, it answers `line_too_long` once and drops the line's bytes up to and including its LF. `KeelMCP`'s limit is a parameter, 16 MiB unless the server sets another.
- **One at a time.** The server handles lines in the order they arrive, and writes every answer to a line before it handles the next. Each message it writes is one line of compact JSON ended by an LF. Standard output carries nothing else; a server's logs go to standard error.
- **End of input.** When standard input ends, the server handles a last line that has no LF like any other, writes its answers, and stops with exit status 0, having answered every request it read.
- **A closed output.** When a write fails because the client closed its end, the server stops at once with exit status 0 and handles nothing more.
- **Other failures.** When reading standard input fails for any other reason than an interrupted call, or writing standard output fails for any other reason than a closed output, the server stops with an exit status other than 0.

## Messages

A server checks each line in this order, and the first check that applies decides the outcome. Faults are named as in `faults.json`, and a fault's answer carries the request's `id` when that is a string or an integer, and `null` otherwise.

1. A line over the limit: `line_too_long`, with `id` `null`.
2. A line that is not one JSON value: `not_json`, with `id` `null`. A server may refuse a value nested deeper than it reads the same way; `KeelMCP` reads 128 levels of arrays and objects.
3. A value that is not an object, a batch array included: `not_an_object`, with `id` `null`.
4. An object without `method` that has `result` or `error` is a response. The server sends no requests, so it ignores every response.
5. `jsonrpc` other than the string `"2.0"`: `jsonrpc_invalid`.
6. `method` missing or not a string: `method_missing`.
7. `id` present but not a string or an integer (`null`, a fraction, a Boolean, an array or an object): `id_invalid`, with `id` `null`.
8. No `id`: a notification. The server ignores it, whatever its method and params, and answers nothing.
9. `params` present and neither an object nor `null`: `params_invalid`. A missing or `null` `params` is an empty object.
10. The request's era, from its `params._meta` (Eras, below), then its method in that era.

## Eras

A server serves handshake revisions and stateless revisions, each list newest first; `KeelMCP` takes both lists as parameters. A request names its era by `io.modelcontextprotocol/protocolVersion` in `params._meta`:

- **No such member** (or no `_meta` object): the handshake era.
- **Not a non-empty string:** `meta_invalid`, its `member` that name.
- **A revision the server does not serve:** `version_unsupported`, with `supported` (every served revision: the stateless list, then the handshake list) and `requested`.
- **A served handshake revision:** the handshake era. The session's negotiated revision stays what `initialize` agreed.
- **A served stateless revision:** the stateless era, after two checks. `io.modelcontextprotocol/clientCapabilities` must be an object, and `io.modelcontextprotocol/clientInfo`, when present, an object with a string `name` and a string `version`; otherwise `meta_invalid`, its `member` the name at fault.

### The handshake era

- **`initialize`** answers `protocolVersion`, `capabilities`, `serverInfo` (`name`, `version`, and `title` when the server has one) and `instructions` when the server has them. `protocolVersion` is the request's `params.protocolVersion` when the server serves it as a handshake revision, and the newest handshake revision otherwise, a missing one included. A server that serves no handshake revision answers `method_not_found`; a second `initialize` gets `already_initialized`.
- **`notifications/initialized`** is a notification and changes nothing. Requests after `initialize` need not wait for it.
- **`ping`** answers `{}`, before `initialize` too.
- **`server/discover`** belongs to the stateless era: in this era it gets `method_not_found`, before `initialize` too, so a client learns to fall back to `initialize`.
- **Calls before `initialize`.** Every other request before a successful `initialize` gets `not_initialized`, whether or not the server implements its method. After it, a method the server does not implement gets `method_not_found`.

### The stateless era

- **No session.** A stateless request needs no `initialize`, and none changes the session's state.
- **`server/discover`** answers `supportedVersions` (as in `version_unsupported`), `capabilities`, `instructions` when the server has them, and the cache hints `ttlMs` and `cacheScope` the server sets.
- **Every result** of the era carries `resultType` `"complete"` and the server's identity, as in `serverInfo`, under `io.modelcontextprotocol/serverInfo` in the result's `_meta`. A fault carries neither.
- **Removed methods.** `initialize` and `ping` get `method_not_found`, and so does every method the server does not implement.

`capabilities` lists what a server serves beyond these methods; a server that serves nothing more answers `{}`, and a server with tools answers `{"tools": {"listChanged": false}}` (Tools, below).

## Tools

A server's tools are a registry, in an order the server sets: each tool has a `name`, a `title`, a `description`, an `inputSchema` and an `outputSchema`, both schemas of the subset in [`spec/jsonschema/`](../jsonschema/README.md) whose root has `type` `"object"`, and four annotations. A server with no tool serves neither method below, so each gets `method_not_found`. A server with tools serves both in both eras: in the handshake era after `initialize`, as every other method; in the stateless era with what every result of the era carries.

- **Names.** A tool's name is 1 to 128 characters, each an ASCII letter, a digit, `_`, `-` or `.`, and no two tools share one. The registry never changes while the server runs, so the server sends no `notifications/tools/list_changed`.
- **Annotations.** Every tool sets all four hints, `readOnlyHint`, `destructiveHint`, `idempotentHint` and `openWorldHint`, because the protocol's defaults are the cautious ones. Hints describe a tool to a client; they are never a check the server makes.

### `tools/list`

- **The result** is `tools`, the registry's tools in its order, each as `name`, `title`, `description`, `inputSchema`, `outputSchema` and `annotations` with its four hints; and `nextCursor` when tools follow the page.
- **Pages.** A server returns every tool in one page, or sets a page size, a number of tools. With a page size, a page holds the tools from the cursor's position, the first tool when there is no cursor, up to that many; when tools follow, `nextCursor` is the position of the next page's first tool in the registry, counted from 0, written in decimal with no sign and no leading zero.
- **Cursors.** A missing or `null` `params.cursor` asks for the first page. Any other value must be a cursor the server could have set in `nextCursor`, a string as above naming a position greater than 0, below the number of tools and a whole multiple of the page size; otherwise `params_member_invalid`, its `member` `"cursor"`. A server that returns every tool in one page sets no cursor, so it refuses every cursor.
- **Cache hints.** In the stateless era the result also carries `ttlMs` and `cacheScope`, the hints `server/discover` carries. In the handshake era it carries neither.

### `tools/call`

`params.name` names the tool and `params.arguments` holds its arguments. The server checks a call in this order, and the first check that applies decides the outcome:

1. `name` missing or not a string: `params_member_invalid`, its `member` `"name"`.
2. A name the registry does not hold, compared byte for byte: `tool_unknown`, with that `name`.
3. `arguments` present and neither an object nor `null`: `params_member_invalid`, its `member` `"arguments"`. Missing or `null` arguments are an empty object.
4. Arguments that fail the tool's `inputSchema`: `arguments_invalid`, with the `pointer` into the arguments where they fail, as `spec/jsonschema/` reports it ([Where a failure is reported](../jsonschema/README.md#where-a-failure-is-reported)).
5. The tool runs with the arguments as they came.
6. An answer that fails the tool's `outputSchema`, whether or not it reports an error: `answer_invalid`, with the `pointer` into the answer where it fails, as for the arguments. A client may check `structuredContent` against the schema on an error result too, so the fault is the server's own and a client never receives structured content its listing does not describe.
7. Otherwise the tool's answer is the result.

A tool answers with an object and whether it reports an error. The result is `structuredContent`, that object; `content`, exactly one block, `{"type": "text", "text": <text>}`, whose text is that object written as compact JSON, so a client that reads only `content` reads the same value; and `isError`, `true` when the tool reports an error and `false` otherwise. Every other outcome of a tool, a refusal of its own included, is the tool's answer: the server adds no prose to it.

## Guidance

What an agent reads before it uses a server's tools: an orientation and a list of sections, each with an `id`, a `title` and a `text`, in an order the server sets. The server sends the orientation as its `instructions`, so the two never drift, and a tool the server's registry names returns the guidance document; that tool's name, arguments and result envelope are the server's own.

- **Section ids** are dot-separated words of lowercase letters, digits and `_`, each starting with a letter, such as `workflow` or `formulas.functions`, and no two sections share one.
- **The document** is an object: `orientation`, the orientation; `contents`, every section in order as `id`, `title` and `bytes`; and `sections`, the sections asked for, each as its `id`, `title` and `text`. `bytes` is the length of that section's object as `sections` carries it, written as compact JSON in UTF-8 (below), so an agent can plan its reads.
- **Asking for sections.** A call asks for a list of ids, possibly empty, compared byte for byte. The document carries each section asked for once, in the order of the sections, whatever order the list gives; with an empty list it carries the contents alone. An id no section has is refused, and the refusal names every such id, in the order the list gives, once each.
- **Caps.** The server sets a cap on the orientation, on each section and on the whole document. The orientation's length in UTF-8 bytes, each section's `bytes` and the length of the document with every section asked for, written the same way, stay within their caps; guidance that passes one is refused when it is made, before anything is served.
- **Compact JSON.** A value written with no whitespace between its tokens, where a string writes `"` as `\"`, `\` as `\\`, the backspace, form feed, line feed, carriage return and tab as `\b`, `\f`, `\n`, `\r` and `\t`, every other character below U+0020 as `\u` and four lowercase hexadecimal digits, and every other character as itself. Lengths do not depend on the order of an object's members.

## Faults

`faults.json` lists every fault by name, sorted by name, with its JSON-RPC code, its message and, for a fault with data, the JSON Schema of its `data`. A fault's message is the registry's, the same for every occurrence, and what differs between occurrences travels in `data`. The registry validates against `faults.schema.json`.

## Cases

Every manifest follows [`../conventions/fixtures.schema.json`](../conventions/fixtures.schema.json) and the rules in [`../conventions/README.md`](../conventions/README.md).

- **Input.** A case's `input` is what the client writes on standard input. In the `json` form it is an array, and each item is one message, written as compact JSON and an LF. The `text` and `generate` forms are the exact bytes, for cases about framing.
- **Expected.** A case's `expected` is `{ "output": [<pattern>, ...] }`: every message the server writes on standard output, in order, one pattern each. After the input the client closes standard input; the server then writes nothing more and stops with exit status 0.
- **Patterns.** An object pattern lists only the members it checks, so a member it leaves out may hold anything. `"$any"` matches any value that is present; `{ "$absent": true }` requires the member to be missing; `{ "$exact": <value> }` compares the whole value. An array matches an array of the same length item by item. Numbers compare by value; every other value compares as JSON.
- **The server under test** serves the handshake revisions `2025-11-25` and `2025-06-18` and the stateless revision `2026-07-28`, has a name, a version and instructions, and reads lines of at most 1024 bytes. In `framing.json`, `messages.json`, `handshake.json` and `stateless.json` the cases check that identity, instructions, capabilities and cache hints are present, never what they say, and the only method they send beyond this contract's is `unknown/method`, which no server implements, so a consumer runs them on its own server.
- **The conformance registry.** For `tools.json` and `guidance.json` the server under test serves the tools and the guidance of `conformance.json` in place of its own, its page size, and the orientation as its instructions. A tool answers as its `answer` says: `arguments` with `{"arguments": <the arguments>}`; `error` with the same object, reporting an error; `guidance` with the guidance document for the ids in its `sections` argument, none when it is missing, or, when an id is refused, with `{"unknownSections": [<each id refused>]}`, reporting an error.
- **Messages.** Cases check each fault's code and data. A pattern cannot compare one member with another, so a runner also checks every `tools/call` result's `content` against its `structuredContent` (Tools, above), as `KeelMCP`'s tests do; they also check every message against the registry.
