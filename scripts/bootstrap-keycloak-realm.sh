#!/usr/bin/env bash
echo "Keycloak realm bootstrap runs as a Helm post-install Job (keycloakRealm.bootstrap)." >&2
echo "Reconcile with: helm upgrade or terraform apply" >&2
exit 1