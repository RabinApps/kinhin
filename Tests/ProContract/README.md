# Image library contract, version 1

What the Kinhin app and the Kinhin Pro image library say to each other. This first version covers
**recipes**: what an image is made from, never the image itself. A recipe holds no operating system
files. The files in `fixtures/` are checked by the tests on both sides, so change them together.

## Requests

- The base address is `https://pro.kinhin.dev`. Every route starts with `/api/images/v1`.
- Every request sends `Authorization: Bearer <token>`. Browsers may use a session cookie instead.
- Bodies are JSON, UTF-8. Times are ISO 8601 in UTC. Readers ignore fields they don't know.
- Every response, success or failure, sends `Cache-Control: no-store`.

## Who can do what

A caller is a person or a machine, with a role in each workspace they belong to.

| Caller                       | List and read | Save | Delete | Activity |
| ---------------------------- | ------------- | ---- | ------ | -------- |
| Machine (any workspace role) | yes           | no   | no     | no       |
| Member                       | yes           | no   | no     | no       |
| Admin or owner               | yes           | yes  | yes    | yes      |

A workspace the caller isn't in answers `404 NOT_FOUND`, the same as one that doesn't exist.

## The recipe document

`document` is the recipe as a JSON **string**. `sha256` is the lowercase hex SHA-256 of that
string's UTF-8 bytes. The service stores and returns the string unchanged, and both sides check the
hash. Parsed, a document is:

| Field             | Type                                         | Notes                                                                                                 |
| ----------------- | -------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `schema`          | `1`                                          | A reader refuses a number it doesn't know                                                             |
| `runtime`         | `"tart"`, `"container"` or `"docker"`        |                                                                                                       |
| `guest`           | `"macos"` or `"linux"`                       | `container` and `docker` are always `linux`                                                           |
| `base`            | `{ "reference": string, "digest"?: string }` | `reference` has no digest in it; `digest` is `sha256:` and 64 hex digits                              |
| `platform`        | `"linux/arm64"` or `"linux/amd64"`, optional | Only for `container` and `docker`                                                                     |
| `labels`          | string array                                 | May be empty                                                                                          |
| `toolchains`      | object, optional                             | `specs`, `brew`, `stacks`: string arrays. `releases`: tool to `{ checksum?, repository?, base_url? }` |
| `dockerInside`    | boolean, optional                            | The image has Docker installed; only for `container`                                                  |
| `provisionScript` | string, optional                             | The setup script's text                                                                               |

Unknown fields at the top level are refused, so a newer client can't save something an older one
would silently drop. Raise `schema` to add one.

## Limits

- `document` is at most 262,144 bytes. A request body is at most 600,000 bytes.
- A recipe name matches `^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$`. Names are compared without case.
- A workspace holds at most 200 recipes. The service keeps the newest 50 versions of each.

## Routes

### `GET /api/images/v1/me`

`200` `{ "caller": { "kind": "user"|"machine", "id", "name" }, "workspaces": [{ "id", "role" }] }`.
A workspace may also carry `name`.

### `GET /api/images/v1/workspaces/:workspace/recipes`

`200` `{ "recipes": [Summary] }`, by name. Summary is
`{ "name", "runtime", "guest", "base", "latestVersion", "sha256", "updatedAt", "updatedBy" }`, where
`base` is the latest document's `base`, `sha256` is its hash and `updatedBy` is a display name.

### `POST /api/images/v1/workspaces/:workspace/recipes/:name/versions`

Body `{ "document", "sha256", "parent" }`. `parent` is the latest version number the caller has
seen, or `0` for a new recipe. The answer is `{ "version": Version }`:

- `201` when it was saved.
- `200` with the latest version when `document` is identical to it, whatever `parent` says, so a
  retried save is safe.
- `409 VERSION_CONFLICT` when the latest version isn't `parent`. `details.latestVersion` has it.

Version is `{ "name", "version", "sha256", "createdAt", "createdBy" }`. Version numbers start at 1
and are never reused, also after the recipe is deleted and saved again: then the first version is
one more than the last one was, and `parent` is `0`.

### `GET /api/images/v1/workspaces/:workspace/recipes/:name/versions`

`200` `{ "versions": [Version] }`, newest first.

### `GET /api/images/v1/workspaces/:workspace/recipes/:name/versions/:version`

`:version` is a number or `latest`. `200` `{ "version": Version, "document": string }`.

### `DELETE /api/images/v1/workspaces/:workspace/recipes/:name`

`204`. Removes every stored document of the recipe, not only its listing.

### `GET /api/images/v1/workspaces/:workspace/activity`

`200` `{ "events": [{ "at", "action", "recipe", "version", "by" }] }`, newest first, at most 100.
`action` is `saved`, `read` or `deleted`. `version` is null for `deleted`. A read is one document
download.

## Errors

`{ "error": { "code", "message", "details"? } }`, the Relay's shape. Clients show `message` and act
on `code`; an unknown code is handled by its status.

| Status | Code                  | When                                                       |
| ------ | --------------------- | ---------------------------------------------------------- |
| 400    | `INVALID_REQUEST`     | The body, name or version isn't valid                      |
| 400    | `HASH_MISMATCH`       | `sha256` isn't the hash of `document`                      |
| 401    | `UNAUTHENTICATED`     | No sign-in, or one that is no longer valid                 |
| 403    | `FORBIDDEN`           | The caller's role, or being a machine, doesn't allow it    |
| 404    | `NOT_FOUND`           | No such workspace, recipe, version or route                |
| 405    | `METHOD_NOT_ALLOWED`  |                                                            |
| 409    | `VERSION_CONFLICT`    | Someone saved a newer version                              |
| 409    | `RECIPE_LIMIT`        | The workspace has 200 recipes                              |
| 413    | `PAYLOAD_TOO_LARGE`   | Over a size limit                                          |
| 422    | `INVALID_RECIPE`      | `document` isn't a recipe this service accepts             |
| 500    | `INTERNAL_ERROR`      |                                                            |
| 503    | `STORAGE_UNAVAILABLE` | The encryption key is missing or can't open what is stored |
| 503    | `SIGN_IN_UNAVAILABLE` | The Relay can't say who is calling right now               |
