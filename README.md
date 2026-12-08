# Swift 1.5 IQ3_S on Basalt — an Olares app

An Olares model application that runs the **Swift 1.5 Qwen3.8-Flash-Next IQ3_S** tune on
[Basalt v0.7.1](https://github.com/jesdga95/basalt), built on the same skeleton the store's
Strata model apps use: `llm-init` downloads and publishes the model card, a wrapper converts
the GGUF to a `.basalt` pack once, and `basalt serve` answers on an OpenAI endpoint that the
Model Console and Router front.

```
basalt-swift-app/
  basaltswiftiq3s/            the chart (lints OK; packaged as basaltswiftiq3s-0.1.0.tgz)
    OlaresManifest.yaml       envs, entrances, accelerator, ceilings
    templates/basalt.yaml     engine Deployment + Service "strata" (llm-init's proxy target)
    templates/llm-init.yaml   Model Console, downloader, /v1 proxy
    templates/wrappers.yaml   the wrapper: wait → convert → serve; readiness probe
  image/Dockerfile            CUDA 13 runtime + Basalt 0.7.1 archive + tools/convert
  image/build.sh              build --platform linux/amd64, optional push
```

## The two things that must happen before install

1. **The image has to be in a registry Olares can pull.** Olares pulls, never builds.
   GHCR is the default — the four steps are in **Hosting on GHCR** below. Short version:
   ```sh
   cd basalt-swift-app/image
   GHCR_USER=<github-username> ./build.sh                                        # build only
   GHCR_USER=<github-username> PUSH=1 GHCR_TOKEN=<classic PAT write:packages> ./build.sh
   ```
   `docker login` reads the token from stdin — never put a password in a command argument.
   Then set the pushed reference in `basaltswiftiq3s/values.yaml` under `images.basalt`
   and re-run `olares-cli chart package basaltswiftiq3s`.
2. **The GPU is exclusive.** The app requests 23 Gi of the 23.89 GiB card, so
   `strataqwen38swift` must be stopped first: `olares-cli market stop strataqwen38swift`.
   That also stops the model this conversation runs on, so it is a deliberate step, done
   with one confirmation. Rollback is `olares-cli market resume strataqwen38swift`.

## Install and watch

```sh
olares-cli market upload basalt-swift-app/basaltswiftiq3s-0.1.0.tgz
olares-cli market install basaltswiftiq3s --source upload --watch --watch-timeout 240m
```

Expect, in order: an ~85 GiB download (Model Console shows progress) → a CPU-only pack
build (tens of minutes, `kubectl`-free: read it in the engine container's log through the
app's logs view) → the model load. The startup probe tolerates hours by design.

Sizing defaults: 64 Gi request / 78 Gi limit, 23 Gi VRAM, 19 cores, 240 Gi disk. On 93.68 GiB
of RAM the 87 GiB pack keeps its routed experts in RAM with room left over, which is what
Basalt wants; watch for a `RAM floor X GiB of N GiB free` line in the log if it disagrees.

## Verify, then wire into Router

```sh
olares-cli router provider list                     # the app should appear as provider Olares
olares-cli router call chat --model Olares/swift-1.5-qwen38-fn-iq3s -o json --max-tokens 32 "hello"
```

`options.LLMGatewaySupported: true` + `MODEL_NAME` is what makes the app a Router model.
If the row does not appear, add the app's own endpoint as an external provider in the Router
SPA (the key is in `…/Common/huggingface/basalt-data/basaltswiftiq3s/api-key`; console writes
return 401 from inside the Lares container, so the SPA is the place). To run Lares on it,
create a route alias and point Lares's model at the route — one window, because an app-level
stop/start drops the endpoint.

Measure it with [../basalt-on-olares-one/bench/probe.py](../basalt-on-olares-one/bench/probe.py)
against both arms and [../basalt-on-olares-one/SWIFT-IQ3S-UNDER-BASALT.md](../basalt-on-olares-one/SWIFT-IQ3S-UNDER-BASALT.md)
for the protocol and today's Strata baseline (113.8 / 112.7 / 120.2 tok/s warm at 141 W).

## Hosting on GHCR — the exact steps

1. **Create a classic personal access token.** GHCR publishing accepts only classic tokens
   (fine-grained tokens are refused): <https://github.com/settings/tokens> → *Generate new
   token (classic)* → scopes **`write:packages`** (it adds `read:packages` and `repo`) →
   note `ghcr push`, expiry 30 days.
2. **Build and push** (the token goes to `docker login` over stdin, never in an argument):
   ```sh
   cd basalt-swift-app/image
   GHCR_USER=<your-github-username> PUSH=1 GHCR_TOKEN=<the-token> ./build.sh
   ```
   It prints the exact image reference and the `values.yaml` line to set.
3. **Make the package public.** The first push creates it private, and a private image
   cannot be pulled by Olares from this CLI: `olares-cli settings advanced registries` only
   lists, it cannot store a credential. Public packages are also free of the storage quota
   (private draws on the plan's allowance, and this image is gigabytes).
   <https://github.com/settings/packages> → **basalt** → *Package settings* → *Change visibility* → **Public**.
4. **Tell me** the reference — `ghcr.io/<you>/basalt:0.7.1-cuda13` — and confirm visibility.
   I set `values.yaml`, re-lint, re-package, then `market upload` + `market install` after you
   confirm stopping `strataqwen38swift` (the card is exclusive, and it serves this chat).

Run the push yourself and the token never enters this chat. If ghcr.io is slow from the node,
the same script publishes to Docker Hub with `REG=<user>`.

## Prior art (searched 2026-12-08)

Nothing like this exists. The Olares catalog (257 apps) has no Basalt app; its model apps are
Strata (7, incl. the cloneable `stratallmbasev3` engine base) and llama.cpp (2). A GitHub
search for Basalt+Olares returns two host-lane recipes —
[batschu/Inkling-2-Mini-Olares-One-Basalt](https://github.com/batschu/Inkling-2-Mini-Olares-One-Basalt)
(systemd on an Olares One) and `batschu/Qwen4-35B-A3B-RTX5090M-Basalt` — and Basalt publishes
**no container image** (source + release archives + a `Dockerfile` for you to build). Community
Basalt runs on the Olares One (a Reddit tester: "serving Qwen3.8-Flash-Next (~180B MoE) with
Basalt" on a 275HX / 96 GB / 5090-laptop box) are bare-metal, which is exactly the gap this app
fills. Publishing it to the public Market is a `olares-publish` step (Manifest copy + a
`beclab/apps` PR) whenever you want that.

## Deliberate choices, and what is not yet wired


- **`ENGINE_KIND: strata` is spoofed** and the Service is named `strata`, because that is the
  serving kind this `llm-init` build routes `/v1/*` for; the engine that runs is Basalt. The
  alternative — `ENGINE_KIND: ""` (download-only, documented) — needs a manual external
  provider row for the OpenAI endpoint.
- **The GPU injector annotation stays `gpu-inject: strata`** for the same reason: it is the
  key the platform knows for CUDA model apps.
- **The pack key** is `sha256(shard path | engine version | convert args | mtp-dense)`, like
  Strata's pack cache: a new image builds a new pack and keeps the old. Delete
  `…/basalt-data/basaltswiftiq3s/packs/` to force a rebuild.
- **No tuned drafter by default.** Basalt's docs say a pack built without the official drafter
  is slower. The wrapper accepts `BASALT_MTP_DENSE` (a path under `/data`) and
  `BASALT_CONVERT_ARGS` (e.g. `--draft-vocab …`); extract the drafter bytes from a published
  pack with `tools/convert/mtp_fetch.py` (in the image) as a next step. The reference pack
  `Qwen3.8-FN-UD-IQ3_XXS.basalt` is downloaded by default and passed as `--sections-from`.
- **One model per app**, matching the store's shape. Multi-model Basalt (`models[]`, swap,
  `/v1/load`) is a wrapper change, not a chart change.

## Remove it

```sh
olares-cli market uninstall basaltswiftiq3s          # app + its Router row leave; shared cache stays
rm -rf /olares/…/Common/huggingface/basalt-data/basaltswiftiq3s   # the 87 GiB pack, by hand
```
The shared `appCommon/huggingface` downloads are shared with the Strata apps and are not
touched by uninstall.
