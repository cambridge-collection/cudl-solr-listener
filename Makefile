# cudl-solr-listener — image build & push to ECR
#
#   make push DEPLOY=mscat-production
#   make push IMAGE=my-ecr/name
#
# This listener is deployed by several projects, each with its own ECR repository, so IMAGE has
# no default and must be set on the command line, in the environment or in a .env.make file.
#
# Every image is tagged <branch>, git_<sha> and by_<user>. Any of these can be overridden:
#   make push BRANCH=main SHA=abc1234 WHO=someone REGION=eu-west-2 REGISTRY=... IMAGE=...
#
# Builds use --pull --no-cache by default; FRESH=0 reuses cached layers and local base images.
#
# Per-deployment settings go in <DEPLOY>.env.make (gitignored; separate from compose's .env), e.g.
#   AWS_ACCOUNT_ID=<aws-account-id>
#   IMAGE=<ecr-namespace>/<repository-name>
#   AWS=<command that runs the AWS CLI with your credentials>
# Without DEPLOY, .env.make is read if present. If neither AWS_ACCOUNT_ID nor REGISTRY is set,
# the account is looked up with `aws sts`.
#
# Recipes run in a non-interactive bash, so shell aliases/functions for `aws` are not visible;
# set AWS to a command that works there.

SHELL := /bin/bash
.DEFAULT_GOAL := help

ifdef DEPLOY
include $(DEPLOY).env.make
else
-include .env.make
endif

REGION ?= eu-west-1
FRESH  ?= 1
AWS    ?= aws
ifneq ($(filter build push,$(MAKECMDGOALS)),)
ifndef IMAGE
$(error IMAGE is not set; pass the ECR repository name, e.g. IMAGE=my-ecr/name, or set it in <DEPLOY>.env.make)
endif
endif
ifneq ($(filter login build push,$(MAKECMDGOALS)),)
ifndef REGISTRY
ifndef AWS_ACCOUNT_ID
AWS_ACCOUNT_ID := $(shell $(AWS) sts get-caller-identity --query Account --output text 2>/dev/null)
ifeq ($(AWS_ACCOUNT_ID),)
$(error Could not look up AWS_ACCOUNT_ID with '$(AWS) sts get-caller-identity'; check your AWS credentials or set AWS_ACCOUNT_ID or REGISTRY)
endif
endif
REGISTRY := $(AWS_ACCOUNT_ID).dkr.ecr.$(REGION).amazonaws.com
endif
endif

BRANCH := $(shell git branch --show-current 2>/dev/null | tr '/' '-')
SHA    := $(shell git rev-parse --short HEAD)
WHO    := $(shell whoami)
TAGS   := $(BRANCH) git_$(SHA) by_$(WHO)

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
	  | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

.PHONY: login
login: ## Docker login to ECR
	$(AWS) ecr get-login-password --region $(REGION) | docker login --username AWS --password-stdin $(REGISTRY)

# Lambda rejects image indexes, which buildx produces when it attaches provenance attestations.
.PHONY: build
build: ## Build with branch, git sha and user tags
	docker build $(if $(filter 1,$(FRESH)),--pull --no-cache) --platform linux/amd64 --provenance=false $(foreach t,$(TAGS),-t $(REGISTRY)/$(IMAGE):$(t)) ./aws-lambda-listener

.PHONY: push
push: login build ## Log in, build and push all tags
	@set -e; for t in $(TAGS); do docker push $(REGISTRY)/$(IMAGE):$$t; done
