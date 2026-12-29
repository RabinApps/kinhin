# Image library contract, version 1

What the Kinhin app and the Kinhin Pro image library say to each other. This first version covers
**recipes**, which say what an image is made from and hold no operating system files, and the finished
image of a Linux container recipe. A macOS image is never sent. The files in `fixtures/` are checked by the tests on both sides, so change them together.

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

Reading covers images, chunks and usage. Checking and sending chunks, and saving or deleting an image,
need the same role as saving a recipe.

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

- An image is at most 500 blobs and 1,000 chunks. A chunk is 1 to 33,554,432 bytes (32 MiB).
- A workspace stores at most 21,474,836,480 bytes (20 GiB) of chunks. A chunk that several images use
  counts once.

## Routes

### `GET /api/images/v1/me`

`200` `{ "caller": { "kind": "user"|"machine", "id", "name" }, "workspaces": [{ "id", "role" }] }`.
A workspace may also carry `name`.

### `GET /api/images/v1/workspaces/:workspace/recipes`

`200` `{ "recipes": [Summary] }`, by name. Summary is
`{ "name", "runtime", "guest", "base", "latestVersion", "sha256", "updatedAt", "updatedBy" }`, where
`base` is the latest document's `base`, `sha256` is its hash and `updatedBy` is a display name. A
summary also has `image` when the latest version has a finished image (see below).

### `POST /api/images/v1/workspaces/:workspace/recipes/:name/versions`

Body `{ "document", "sha256", "parent" }`. `parent` is the latest version number the caller has
seen, or `0` for a new recipe. The answer is `{ "version": Version }`:

- `201` when it was saved.
- `200` with the latest version when `document` is identical to it, whatever `parent` says, so a
  retried save is safe.
- `409 VERSION_CONFLICT` when the latest version isn't `parent`. `details.latestVersion` has it.

Version is `{ "name", "version", "sha256", "createdAt", "createdBy", "image"? }`. Version numbers start at 1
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
`action` is `saved`, `read` or `deleted` for a recipe, and `image-saved`, `image-read` or
`image-deleted` for a finished image. `version` is null for `deleted`. A read is one download of the
document, or of the image's content. Readers show an action they don't know as it is.

## Finished images

A version of a `container` or `docker` recipe can have one finished image, built from exactly that
version. `Image` is `{ "platform", "size", "sha256", "createdAt", "createdBy" }`, where `size` is the
bytes stored for it and `sha256` is the hash of its content document.

An image is sent as the blobs of its OCI layout, cut into chunks. A chunk is named by the lowercase
hex SHA-256 of its bytes, is private to the workspace, and is stored once however many images use it.

`content` is a JSON **string** like `document`, stored and returned unchanged:

| Field      | Type                               | Notes                                                    |
| ---------- | ---------------------------------- | -------------------------------------------------------- |
| `schema`   | `1`                                |                                                          |
| `platform` | `"linux/arm64"` or `"linux/amd64"` |                                                          |
| `manifest` | string                             | The digest of the OCI image manifest, one of the blobs   |
| `blobs`    | array                              | `{ "digest", "size", "encoding"?, "chunks" }`, see below |

A blob's `digest` is `sha256:` and the hex hash of its bytes, and `size` is their number. Its bytes are
the chunks in `chunks`, joined in order, and decompressed when `encoding` is `"gzip"`. Every chunk but a
blob's last is exactly 32 MiB, so a blob without `encoding` has as many chunks as its `size` needs. The
manifest's blob has one chunk and no `encoding`. The reader checks each chunk, each blob and that the blobs are the ones
the manifest names. Unknown fields are refused at both levels.

To save an image: ask which chunks are missing, send those, then put the content. Chunks no image uses
are removed after about a day, so an upload that stopped can go on where it was. Deleting an image frees
its space at once, except for chunks sent or checked in the last hour, which also go within about a day.

### `POST /api/images/v1/workspaces/:workspace/chunks/check`

Body `{ "chunks": [sha256] }`, at most 1,000. `200` `{ "missing": [sha256] }`: those to send.

### `PUT /api/images/v1/workspaces/:workspace/chunks/:sha256`

The body is the chunk's bytes, with a `Content-Length`. `204` when it is stored, also when it already
was. `400 HASH_MISMATCH`, `413 PAYLOAD_TOO_LARGE` or `409 STORAGE_FULL`.

### `GET /api/images/v1/workspaces/:workspace/chunks/:sha256`

`200` with the bytes, as `application/octet-stream`.

### `PUT /api/images/v1/workspaces/:workspace/recipes/:name/versions/:version/image`

`:version` is a number. Body `{ "content", "sha256" }`, where `sha256` is the hash of `content`. It
replaces the version's image if it has one. The answer is `{ "image": Image }`: `201`, or `200` when the
content is the same as before. `409 MISSING_CHUNKS` when a chunk isn't stored; `details.missing` lists
them, so send those and try again. `422 INVALID_IMAGE` when the recipe can't have an image, it names
another platform, or the content breaks a rule above.

### `GET /api/images/v1/workspaces/:workspace/recipes/:name/versions/:version/image`

`:version` is a number or `latest`. `200` `{ "version": Version, "image": Image, "content": string }`.
`404` when that version has no image.

### `DELETE /api/images/v1/workspaces/:workspace/recipes/:name/versions/:version/image`

`204`. Deleting a recipe deletes its images too.

### `GET /api/images/v1/workspaces/:workspace/usage`

`200` `{ "usedBytes", "limitBytes" }`.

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
| 409    | `MISSING_CHUNKS`      | The content names chunks that aren't stored                |
| 409    | `STORAGE_FULL`        | The chunk would take the workspace over its storage limit  |
| 409    | `RECIPE_LIMIT`        | The workspace has 200 recipes                              |
| 413    | `PAYLOAD_TOO_LARGE`   | Over a size limit                                          |
| 422    | `INVALID_RECIPE`      | `document` isn't a recipe this service accepts             |
| 422    | `INVALID_IMAGE`       | This recipe can't have an image, or `content` isn't valid  |
| 500    | `INTERNAL_ERROR`      |                                                            |
| 503    | `STORAGE_UNAVAILABLE` | The encryption key is missing or can't open what is stored |
| 503    | `SIGN_IN_UNAVAILABLE` | The Relay can't say who is calling right now               |
