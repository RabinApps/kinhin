# kinhin_schema (Dart)

The RPC and config types of kinhin for the Flutter app. `lib/src/generated/` comes from `docs/schema/*.json`; never
edit it by hand. Regenerate it, together with the Rust types, from the root of the repository:

```bash
KINHIN_UPDATE_SCHEMA_TYPES=1 cargo test -p kinhin-schema --test codegen
```

Check the package with `dart analyze` and `dart test` in this folder. It has no runtime dependencies.
