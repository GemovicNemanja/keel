# JSON Schema

The part of JSON Schema (draft 2020-12) Keel validates, how a validator reports where an instance fails, and how a set of schema documents is bundled into one self-contained schema. `KeelJSONSchema` implements it; a validator or bundler in any language runs the same cases.

| File | What it is |
|---|---|
| `README.md` | This contract. |
| `fixtures/validate.json` | Validator cases: a schema, an instance, and whether it is valid or where it fails. |
| `fixtures/refusals.json` | Schemas a validator refuses before it validates anything, with where it refuses them. |
| `fixtures/bundle.json` | Bundling cases: a set of documents, the reference to bundle, and the bundled schema or a refusal. |

## The subset

A validator evaluates these keywords:

| Kind | Keywords | Value |
|---|---|---|
| Any instance | `type` | A type name (`null`, `boolean`, `object`, `array`, `number`, `string`, `integer`), or a non-empty array of them |
| | `const` | Any value |
| | `enum` | An array |
| References | `$ref` | `#` and a JSON pointer naming a schema in the same schema: the root, or a value a keyword holds as a schema |
| | `$defs` | An object of schemas |
| Combinations | `allOf`, `anyOf`, `oneOf` | A non-empty array of schemas |
| | `not`, `if`, `then`, `else` | A schema |
| Objects | `properties` | An object of schemas |
| | `additionalProperties`, `propertyNames` | A schema |
| | `required` | An array of strings |
| | `dependentRequired` | An object whose values are arrays of strings |
| | `minProperties`, `maxProperties` | A non-negative integer |
| Arrays | `items`, `contains` | A schema |
| | `minItems`, `maxItems` | A non-negative integer |
| | `uniqueItems` | A Boolean |
| Strings | `minLength`, `maxLength` | A non-negative integer |
| | `pattern` | A string that compiles as a pattern |
| Numbers | `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum` | A number |
| Annotations | `title`, `description`, `$comment`, `$schema` | A string |
| | `default` | Any value |
| | `examples` | An array |
| | `deprecated` | A Boolean |

A schema is an object of these keywords, or `true` (every instance is valid) or `false` (none is). Annotations assert nothing. `then` and `else` apply only beside `if`.

- **Refused schemas.** A validator refuses a schema, before it validates any instance, when any schema in it uses another keyword, gives a keyword a value of another shape, holds a `$ref` that names nothing in the schema or a value in it that is not a schema (one inside `const` or `required`, or the map `properties` holds), holds a pattern that does not compile, or holds a reference cycle that never descends into the instance: following `$ref`, `allOf`, `anyOf`, `oneOf`, `not`, `if`, `then` and `else` from a `$ref` leads back to that `$ref`.
  The refusal names the member at fault by a JSON pointer into the schema: the unknown keyword, the keyword with the wrong value, the `pattern`, the `$ref`. For a cycle it is the `$ref` that closes it, walking the schema depth-first with members in the order of their names' UTF-8 bytes and items in order.
- **Numbers.** An `integer` is a number with no fractional part, so `2.0` is one. Two numbers are equal when their values are, for `const`, `enum` and `uniqueItems`; two objects are equal when they have the same names with equal values.
- **Strings.** A length counts Unicode code points. A pattern is an ECMA-262 regular expression that may match anywhere in the string unless anchored, and `$` matches only at the end of the string. Keep patterns to the syntax ECMA-262 shares with ICU and Perl.

## Where a failure is reported

A validator reports one failure: a JSON pointer into the instance. Each keyword reports at the instance it applies to, except:

- `required`, `dependentRequired`, `minProperties` and `maxProperties` report at the object.
- `propertyNames`, and an `additionalProperties` of `false`, report at the member. `uniqueItems` reports at the first item that equals an earlier one.
- `properties`, `additionalProperties`, `items`, `allOf`, `$ref`, `then` and `else` report wherever the failure inside them is. `anyOf`, `oneOf`, `not` and `contains` report at the instance they apply to, never at a branch that was only tried.
- A `false` schema reports at the instance it is applied to.

When an instance fails in several places, the first failure in this order is reported: `$ref`; `type`, `const`, `enum`; `allOf` in order, `anyOf`, `oneOf`, `not`, `if` with `then` or `else`. Then, for an object: `required` in order, `dependentRequired` by name, `maxProperties`, `minProperties`, and each member by name, its `propertyNames` before its `properties` or `additionalProperties`.
For an array: `minItems`, `maxItems`, `uniqueItems`, `items` in order, `contains`. For a string: `minLength`, `maxLength`, `pattern`. For a number: `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`. Names are ordered by their UTF-8 bytes.

## Bundling

A bundle turns a schema that references other schemas into one that holds everything it reaches, so it can travel alone, as an MCP tool's input or output schema does.

- **Documents.** The bundler reads a set of schema documents, each named by its path relative to a common folder, folders separated by `/`.
- **References.** `#<pointer>` names a place in the document that holds the reference. `<path>` or `<path>#<pointer>` names a place in the document at that path, relative to the holding document's folder, where `..` steps up a folder and never above the common folder. Every reference reached names a definition, `#/$defs/<name>`; a definition that is nothing but a reference to a definition of the same name elsewhere is that definition.
- **The root.** Bundling starts from a reference resolved from the common folder. While the value there is nothing but a `$ref`, the bundler follows it. The root's own `$defs` is left out of the result.
- **What is reached.** Every definition the root reaches through `$ref`, directly or through other definitions. A `$ref` under `const`, `enum`, `default`, `examples` or `dependentRequired` is data, not a reference, and so is a name under `properties` or `$defs`.
- **Names.** Each reached definition keeps its name, unless different definitions share it. Definitions with one name are one definition when every one of them has the same content, with no reference in it; when any of them differs, each is a different definition. Among different definitions that share a name, the one in the root's document keeps it, or, when the root's document has none, the one whose document path comes first.
  Every other one is named `<stem>_<name>`, where `<stem>` is its document's file name without `.schema.json` or `.json`, with each character other than an ASCII letter, digit or `_` written `_`. When that name is taken, the first of `_2`, `_3` and on that is free is added. Names that are kept are taken first; then the others are named in the order of their names and then their document paths.
- **The result.** The root with every reference rewritten to `#/$defs/<name>` (the name escaped as a JSON pointer segment), and `$defs` holding every reached definition under its name, rewritten the same way; with no `$defs` member when nothing is reached. No reference in the result leaves it.
- **Refusals.** A reference that names no document of the set, nothing in its document, or something other than a definition is refused, and so is a path that climbs above the common folder.

## Cases

Every manifest follows [`../conventions/fixtures.schema.json`](../conventions/fixtures.schema.json) and the rules in [`../conventions/README.md`](../conventions/README.md). Invalid instances and refused schemas each hold one defect, unless the case's `covers` names the order of failures.

- `validate.json`: each case has a `schema` and an `input` of the `json` form, the instance. Its `expected` is `{ "valid": true }`, or `{ "valid": false, "pointer": <pointer> }` for an instance that fails at that pointer.
- `refusals.json`: each case has a `schema`. Its `expected` is `{ "pointer": <pointer> }`: the validator refuses the schema at that pointer into it.
- `bundle.json`: each case has `documents`, an object from each document's path to the document, and `root`, the reference to bundle. Its `expected` is `{ "schema": <schema> }`, the bundled schema, compared as JSON values, or `{ "refused": true }`.
