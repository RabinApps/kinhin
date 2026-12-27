// A validator for docs/schema/rpc.schema.json, with rpc-rust.schema.json for the Rust daemon, and the subset of JSON Schema (2020-12) it uses, so the contract suite
// stays dependency free. A keyword outside the subset throws: the schema can never hold a rule this skips.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

/** The engine under test: `swift`, or `rust`, whose daemon answers more methods and says more in some answers. */
export const ENGINE = process.env.KINHIN_CONTRACT_ENGINE ?? "swift";
if (!["rust", "swift"].includes(ENGINE)) throw new Error(`KINHIN_CONTRACT_ENGINE is swift or rust, not ${ENGINE}`);

const read = (name) =>
  JSON.parse(readFileSync(join(dirname(fileURLToPath(import.meta.url)), "../../docs/schema", name), "utf8"));

/** `ours` with what rpc-rust.schema.json adds: methods, types, and optional fields of types that both daemons have. */
export function withRustMethods(ours, rust) {
  const merged = structuredClone(ours);
  Object.assign(merged.$defs, rust.$defs);
  Object.assign(merged["x-methods"], rust["x-methods"]);
  for (const [type, fields] of Object.entries(rust["x-fields"])) Object.assign(merged.$defs[type].properties, fields);
  return merged;
}

const ofBoth = read("rpc.schema.json");
export const schema = ENGINE === "rust" ? withRustMethods(ofBoth, read("rpc-rust.schema.json")) : ofBoth;

const ANNOTATIONS = new Set(["$schema", "$id", "title", "description", "$comment", "$defs", "format", "contentMediaType"]);

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

const typeMatches = (value, type) =>
  ({
    null: value === null,
    boolean: typeof value === "boolean",
    integer: Number.isInteger(value),
    number: typeof value === "number",
    string: typeof value === "string",
    array: Array.isArray(value),
    object: isObject(value),
  })[type] ?? false;

function check(value, rules, path, strict, errors) {
  if (rules === true) return;
  if (rules === false) return errors.push(`${path}: not allowed`);
  for (const [keyword, rule] of Object.entries(rules)) {
    if (ANNOTATIONS.has(keyword) || keyword.startsWith("x-")) continue;
    switch (keyword) {
      case "$ref": {
        // The whole config: `ConfigSchemaParityTests` and the crate kinhin-config check that one.
        if (rule.startsWith("config.schema.json")) break;
        const name = rule.replace(/^(rpc\.schema\.json)?#\/\$defs\//, "");
        if (!schema.$defs[name]) throw new Error(`unresolved ${rule}`);
        check(value, schema.$defs[name], path, strict, errors);
        break;
      }
      case "type":
        if (![rule].flat().some((type) => typeMatches(value, type))) errors.push(`${path}: expected ${rule}`);
        break;
      case "enum":
        if (!rule.includes(value)) errors.push(`${path}: ${JSON.stringify(value)} is not one of ${rule}`);
        break;
      case "const":
        if (value !== rule) errors.push(`${path}: expected ${JSON.stringify(rule)}`);
        break;
      case "minimum":
        if (typeof value === "number" && value < rule) errors.push(`${path}: below ${rule}`);
        break;
      case "pattern":
        if (typeof value === "string" && !new RegExp(rule, "u").test(value)) errors.push(`${path}: does not match ${rule}`);
        break;
      case "contentEncoding":
        if (typeof value === "string" && !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(value)) {
          errors.push(`${path}: not base64`);
        }
        break;
      case "items":
        if (Array.isArray(value)) value.forEach((item, index) => check(item, rule, `${path}[${index}]`, strict, errors));
        break;
      case "required":
        if (isObject(value)) for (const key of rule) if (!(key in value)) errors.push(`${path}.${key}: required`);
        break;
      case "properties":
      case "additionalProperties":
        break; // below
      case "if": {
        const probe = [];
        check(value, rule, path, false, probe);
        const branch = probe.length === 0 ? rules.then : rules.else;
        if (branch) check(value, branch, path, strict, errors);
        break;
      }
      case "then":
      case "else":
        break;
      default:
        throw new Error(`unsupported schema keyword ${keyword}`);
    }
  }
  if (isObject(value)) {
    for (const [key, item] of Object.entries(value)) {
      if (rules.properties && key in rules.properties) check(item, rules.properties[key], `${path}.${key}`, strict, errors);
      else if ("additionalProperties" in rules) check(item, rules.additionalProperties, `${path}.${key}`, strict, errors);
      // JSON Schema leaves objects open; the suite closes them so a field the schema lacks is caught.
      else if (strict && rules.type === "object" && rules.properties) errors.push(`${path}.${key}: not in the schema`);
    }
  }
}

/** The paths where `value` breaks the definition `name` of the schema; empty when valid. */
export function violations(name, value, { strict = true } = {}) {
  const errors = [];
  check(value, { $ref: `#/$defs/${name}` }, "$", strict, errors);
  return errors;
}

/**
 * Checks one exchange against the method table: a payload the daemon accepted must fit the request type, and what it
 * answered must fit the response type. Returns the problems, empty when the exchange is valid.
 */
export function exchangeProblems(method, requestPayload, reply) {
  const entry = schema["x-methods"][method];
  if (!entry) return [`${method}: not in the schema's method table`];
  if (!reply.ok) return [];
  const problems = [];
  if (requestPayload !== undefined) {
    if (!entry.request) problems.push(`${method}: takes no payload`);
    else problems.push(...violations(entry.request, requestPayload).map((p) => `${method} request ${p}`));
  } else if (entry.request && !entry.requestOptional) {
    problems.push(`${method}: answered ok without its required payload`);
  }
  if (reply.payload !== undefined) {
    if (!entry.response) problems.push(`${method}: answered a payload the schema does not have`);
    else problems.push(...violations(entry.response, reply.payload).map((p) => `${method} response ${p}`));
  } else if (entry.response && !entry.responseOptional) {
    problems.push(`${method}: answered no payload`);
  }
  return problems;
}
