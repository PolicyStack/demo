sed -i -e 's/^  acm:$/&\n    enabled: true/' -e 's/^  gitops:$/&\n    enabled: true/' values/clusters/demo-hub.yaml
