#!/usr/bin/env bash
echo "Prefer Terraform: set create_cloudsentry_secrets=true and TF_VAR_gemini_api_key / TF_VAR_cloudsentry_aws_*" >&2
echo "Or create secrets manually and set create_cloudsentry_secrets=false." >&2
exit 1