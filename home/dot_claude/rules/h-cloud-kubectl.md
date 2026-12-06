# h-cloud cluster: through the MCP servers, not kubectl

Agents have no cluster credentials: `cluster-auth.sh` needs the user's age key, which the agents' vault account doesn't hold. Read the cluster through the `litellm-tools` MCP servers instead; don't run `kubectl`, `flux`, `helm`, `talosctl` or `k9s` against h-cloud, and don't look for a kubeconfig, talosconfig or age key.

- `flux-*`: Kubernetes and Flux reads, all namespaces: `get_kubernetes_resources`, `get_kubernetes_logs`, `get_kubernetes_events`, `trace_kubernetes_resource`, `get_flux_instance`, `diff_kubernetes_manifest`, `get_kubernetes_metrics`.
- `prometheus-*` for metrics, alerts and rules; `victorialogs-*` for logs past the pod's lifetime; `talos-*` for node state (`talos_get`, `talos_logs`, `talos_dmesg`).
- `flux_write-*` (reconcile, suspend, resume): only when the user asks, or as a sweep's health gate after a merge.
- `kube_debug-*` (`pods_exec`, `pods_delete`, `resources_scale`, `resources_create_or_update` for a restart annotation or a Job, `resources_delete` for a Job): for debugging when reads aren't enough. Say why before the call, batch commands into one exec (`sh -c '…'`), and never run a command that prints a pod's environment or Secret values. Its ClusterRole `agent-debug` covers pods, Deployments, StatefulSets, DaemonSets and Jobs only.
- Never print or copy Secret values. The read servers can't see Secrets: "No resources found" for one means hidden, not absent.
- Changes go through Git in `~/Dev/h-cloud`: Flux applies them on its interval and Stakater Reloader restarts pods whose ConfigMaps or Secrets changed, so wait for that. Anything the MCP servers can't do (`apply`, port-forward, deleting a PVC, database cluster, CRD or namespace, Talos changes) goes to the user as the exact command.
- If those tools are missing from the session, say so and stop; the user restarts the session or checks the gateway key.

This applies to me and to every subagent I dispatch.
