---
name: flux-schema
description: Validate Kubernetes manifests, kustomize directories and Flux resources against JSON schemas with the flux-schema CLI. Use after editing Kubernetes YAML (Deployment, CiliumNetworkPolicy, PodMonitor, Certificate, HelmRelease, any CRD), before committing or opening a PR.
---

# Validate with flux-schema

`flux-schema` is installed on the image. Run it on the changed directory instead of reading the YAML by eye.

```sh
flux-schema validate <dir-or-file> -v
```

- In a repo with a `.fluxschema.yml` (talos-gitops has one, and `scripts/validate.sh <path>` wraps it) the config sets the catalogs; run it from the repo root.
- Otherwise name them: `--schema-location default --schema-location ecosystem --schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.Kind}}_{{.Version}}.json'`.
- A directory with a `kustomization.yaml` is built first: validate the directory, not single files.
- Hosts: `raw.githubusercontent.com` (the default and datree catalogs) and `schemas.fluxoperator.dev` (the `ecosystem` catalog: Cilium, cert-manager, Prometheus operator and other CNCF CRDs). Both are on the egress allowlist. `Bad Gateway` or a connection reset on a schema URL means a host is not allowlisted: name it to the user, do not retry.
- `schema not found` means no catalog has the kind: add a schema location or skip rule, do not drop the resource.
- Fix what it reports in the manifest. Do not add `--skip-kind` to make a run pass.
