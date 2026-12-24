# make up      build a local cluster and deploy everything
# make attack  try to break it
# make down    delete the cluster
# make lab     install onto your current cluster instead (home lab)
.PHONY: up lab attack down test

up:
	bash scripts/create-cluster.sh
	bash scripts/install-stack.sh
	bash scripts/deploy-app.sh

lab:
	SKIP_CNI=1 bash scripts/install-stack.sh
	bash scripts/deploy-app.sh

attack:
	bash attacks/run.sh

down:
	kind delete cluster --name lab

test:
	shellcheck scripts/*.sh attacks/*.sh
	kubeconform -strict -summary -ignore-missing-schemas app/ policies/*.yaml
	kyverno test policies/tests
