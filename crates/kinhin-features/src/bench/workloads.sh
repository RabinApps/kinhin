# What each tool of the catalog does once it is installed: a small build or run of what is written here. Nothing is
# fetched and no credential is read. From ToolchainWorkloads.swift.
#
# `#: ID: NAME` begins a script. It exits 77 when it cannot run in a guest, after saying why.
# `#- ID: REASON` stands for one that cannot run offline.
#: node: node script
cat > t.js <<'EOF'
let t = 0; for (let i = 0; i < 2000000; i++) { t = (t * 31 + i) % 1000003; } console.log(t);
EOF
node t.js </dev/null
#: go: go build
export GOTOOLCHAIN=local
printf 'module bench\n\ngo 1.21\n' > go.mod
cat > main.go <<'EOF'
package main

import "fmt"

func main() {
	t := 0
	for i := 0; i < 2000000; i++ { t = (t * 31 + i) % 1000003 }
	fmt.Println(t)
}
EOF
go build -o bench . </dev/null && ./bench
#: rust: cargo build
command -v cc >/dev/null 2>&1 || { echo "no C compiler (cc) in the guest"; exit 77; }
mkdir -p src
printf '[package]\nname = "bench"\nversion = "0.1.0"\nedition = "2021"\n' > Cargo.toml
cat > src/main.rs <<'EOF'
fn main() { let mut t: u64 = 0; for i in 0..2_000_000u64 { t = (t * 31 + i) % 1000003; } println!("{}", t); }
EOF
cargo build --offline -q </dev/null && ./target/debug/bench
#: python: python script
cat > t.py <<'EOF'
t = 0
for i in range(2000000):
    t = (t * 31 + i) % 1000003
print(t)
EOF
python t.py </dev/null
#: ruby: ruby script
ruby -e 't = 0; 2_000_000.times { |i| t = (t * 31 + i) % 1000003 }; puts t' </dev/null
#: java: javac + java
cat > Bench.java <<'EOF'
class Bench { public static void main(String[] a) { long t = 0; for (int i = 0; i < 2000000; i++) { t = (t * 31 + i) % 1000003; } System.out.println(t); } }
EOF
javac Bench.java </dev/null && java Bench </dev/null
#: bun: bun script
cat > t.js <<'EOF'
let t = 0; for (let i = 0; i < 2000000; i++) { t = (t * 31 + i) % 1000003; } console.log(t);
EOF
bun t.js </dev/null
#: deno: deno run
cat > t.js <<'EOF'
let t = 0; for (let i = 0; i < 2000000; i++) { t = (t * 31 + i) % 1000003; } console.log(t);
EOF
deno run --no-prompt t.js </dev/null
#: uv: uv venv
uv venv .venv </dev/null
#: zig: zig run
cat > main.zig <<'EOF'
const std = @import("std");
pub fn main() void {
    var t: u64 = 0;
    var i: u64 = 0;
    while (i < 2000000) : (i += 1) { t = (t * 31 + i) % 1000003; }
    std.debug.print("{}\n", .{t});
}
EOF
zig run main.zig </dev/null
#: erlang: erl eval
erl -noshell -eval 'io:format("~p~n", [lists:foldl(fun(I, T) -> (T * 31 + I) rem 1000003 end, 0, lists:seq(1, 2000000))]), halt().' </dev/null
#: elixir: elixir eval
elixir -e 'IO.puts(Enum.reduce(1..2_000_000, 0, fn i, t -> rem(t * 31 + i, 1000003) end))' </dev/null
#: kotlin: kotlinc + java
echo 'fun main() { var t = 0L; for (i in 0 until 2000000) { t = (t * 31 + i) % 1000003 }; println(t) }' > hello.kt
kotlinc hello.kt -include-runtime -d hello.jar </dev/null 2>&1 | tail -n 3
java -jar hello.jar </dev/null
#- scala: Scala 3's launcher resolves its compiler from the network on first use
#- clojure: the Clojure CLI resolves org.clojure/clojure from Maven on first run
#: dart: dart run
cat > t.dart <<'EOF'
void main() { var t = 0; for (var i = 0; i < 2000000; i++) { t = (t * 31 + i) % 1000003; } print(t); }
EOF
dart t.dart </dev/null
#: lua: lua script
lua -e 'local t = 0 for i = 1, 2000000 do t = (t * 31 + i) % 1000003 end print(t)' </dev/null
#: julia: julia eval
julia -e 'println(foldl((t, i) -> (t * 31 + i) % 1000003, 1:2000000; init = 0))' </dev/null
#: php: php script
php -r '$t = 0; for ($i = 0; $i < 2000000; $i++) { $t = ($t * 31 + $i) % 1000003; } echo $t, "\n";' </dev/null
#: dotnet: dotnet new + build
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
dotnet new console -o app </dev/null >/dev/null
cd app && dotnet build -nologo -v q </dev/null
#- pnpm: pnpm resolves its own config dependencies from the registry on first use
#: yarn: yarn init + install
yarn init -y </dev/null >/dev/null && yarn install --offline </dev/null
#- playwright: browsers are downloaded on first use; there is no offline workload
#- cypress: the Cypress binary is downloaded on first use; there is no offline workload
#- netlify-cli: every netlify command talks to the Netlify service
#- firebase-tools: every firebase command talks to Google's services
#: typescript: tsc
echo 'const t: number = 1; console.log(t);' > t.ts
tsc t.ts </dev/null
#: eslint: eslint
echo 'const t = 1; console.log(t);' > t.js
echo 'export default [{ rules: { "no-unused-vars": "error" } }];' > eslint.config.mjs
eslint t.js </dev/null
#: prettier: prettier --write
echo 'const t   =  1;' > t.js
prettier --write t.js </dev/null
#- turbo: turbo needs a configured monorepo workspace and talks to its remote cache
#- nx: creating or running an Nx workspace downloads packages
#: cmake: cmake configure + build
command -v c++ >/dev/null 2>&1 || { echo "no C compiler (c++) in the guest"; exit 77; }
printf 'cmake_minimum_required(VERSION 3.10)\nproject(bench CXX)\nadd_executable(bench main.cpp)\n' > CMakeLists.txt
echo 'int main() { return 0; }' > main.cpp
cmake -S . -B build </dev/null >/dev/null && cmake --build build </dev/null >/dev/null
#: ninja: ninja build
printf 'rule touch\n  command = touch $out\nbuild out.txt: touch\n' > build.ninja
ninja </dev/null
#: maven: mvn validate
echo '<project><modelVersion>4.0.0</modelVersion><groupId>bench</groupId><artifactId>bench</artifactId><version>1</version></project>' > pom.xml
mvn -o -q validate </dev/null
#: gradle: gradle help
: > settings.gradle
gradle --offline --no-daemon -q help </dev/null
#- sbt: sbt resolves its launcher and the Scala compiler from the network
#: just: just
printf 'default:\n  @echo hi\n' > justfile
just </dev/null
#: task: task
printf 'version: "3"\ntasks:\n  default:\n    cmds:\n      - echo hi\n' > Taskfile.yml
task </dev/null
#: jq: jq
echo '{"a":1}' | jq .a
#: yq: yq
echo 'a: 1' | yq .a
#: direnv: direnv export
echo 'export BENCH_X=1' > .envrc
direnv allow . </dev/null
direnv export bash </dev/null >/dev/null
#: shellcheck: shellcheck
printf '#!/bin/sh\necho "$1"\n' > t.sh
shellcheck t.sh </dev/null
#: hadolint: hadolint
printf 'FROM scratch\n' > Dockerfile
hadolint --no-fail Dockerfile </dev/null
#: yamllint: yamllint
printf -- '---\na: 1\n' > t.yml
yamllint t.yml </dev/null
#: composer: composer init + validate
composer init --no-interaction --name=bench/bench -q </dev/null
composer validate --no-check-publish -q </dev/null
#- fastlane: fastlane lanes build and ship apps; there is no offline workload
#: terraform: terraform validate
printf 'output "x" {\n  value = 1\n}\n' > main.tf
terraform init -backend=false -input=false </dev/null >/dev/null && terraform validate </dev/null
#: opentofu: tofu validate
printf 'output "x" {\n  value = 1\n}\n' > main.tf
tofu init -backend=false -input=false </dev/null >/dev/null && tofu validate </dev/null
#: kubectl: kubectl dry-run
kubectl create deployment bench --image=bench --dry-run=client -o yaml </dev/null >/dev/null
#: helm: helm create + template
helm create chart </dev/null >/dev/null && helm template chart </dev/null >/dev/null
#: kustomize: kustomize build
printf 'resources:\n  - cm.yaml\n' > kustomization.yaml
printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: bench\n' > cm.yaml
kustomize build . </dev/null >/dev/null
#- k9s: k9s is a terminal UI for a live cluster
#- pulumi: pulumi needs a backend and a project; there is no offline workload
#: packer: packer validate
printf 'variable "x" {\n  default = 1\n}\n' > t.pkr.hcl
packer validate -syntax-only t.pkr.hcl </dev/null
#- trimtest: trimtest has no offline workload yet
#- vault: every vault command talks to a Vault server
#- gh: every gh command talks to github.com
#- awscli: every aws command talks to AWS
#- gcloud: every gcloud command talks to Google Cloud
#- supabase: supabase commands talk to the Supabase service or a Docker stack
#- flyctl: every flyctl command talks to Fly.io
#- flutter: flutter create and build download SDK artifacts on first use
#- expo: eas-cli commands talk to Expo's services
#- react-native: a React Native build needs an app project and CocoaPods' network index
#- vercel: every vercel command talks to Vercel
#- cloudflare: wrangler commands talk to Cloudflare
