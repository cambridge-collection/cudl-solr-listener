# Cudl Solr Listener

The Cudl Solr Listener is a component in the Cambridge Digital Collection Platform. It runs as an AWS Lambda function that processes SNS notifications triggered by the creation or deletion of JSON files used by Solr.

It listens for two event types:
- **ObjectCreated:** Downloads the JSON file from S3, validates it, and submits it via a PUT request.
- **ObjectRemoved:** Deletes the corresponding record via a DELETE request based on the filename.

## Prerequisites

Before running the project locally, ensure that the following containers are running:

- [cudl-solr](https://github.com/cambridge-collection/cudl-solr)
- [cudl-search](https://github.com/cambridge-collection/cudl-search)

## Environment Variables

The Lambda function requires the following environment variables to be set:

- `API_HOST`: The API host for submitting requests.
- `API_PORT`: The port number of the API (optional).
- `API_PATH`: The API path for the submission endpoint.
- `RELEASES_PARTITIONED`: When set to `true`, DELETE requests include an `isReleased` query parameter derived from the object's root directory (`unreleased/...` → `false`, otherwise `true`). Optional; defaults to off.
- `LOG_LEVEL`: Logging verbosity (e.g. `DEBUG`, `INFO`, `WARNING`, `ERROR`). Optional; defaults to `ERROR`.

## Local Build and Run

Before building, log in to the relevant AWS account and ensure that your credentials are correctly set in your environment.

To build and run the project locally using Docker Compose, run:

```bash
docker compose up --force-recreate --build
```

## Building and Pushing to ECR

The `Makefile` builds the Lambda image and pushes it to an ECR repository. Run `make` on its own to list the targets:

- `make login`: logs Docker in to ECR.
- `make build`: builds the image.
- `make push`: logs in, builds and pushes the image.

Several projects deploy this listener, and each one has its own ECR repository. There is no default repository, so you must set `IMAGE` to the repository name. You can pass it on the command line:

```bash
make push IMAGE=my-ecr/name
```

You can also put it in a `<DEPLOY>.env.make` file and select that file with `DEPLOY`:

```bash
make push DEPLOY=mscat-production   # reads mscat-production.env.make
```

An env file looks like this:

```make
AWS_ACCOUNT_ID=<aws-account-id>
IMAGE=<ecr-namespace>/<repository-name>
AWS=<command that runs the AWS CLI with your credentials>
```

If you don't set `DEPLOY`, `make` reads `.env.make` if it exists. Values passed on the command line override the values in the file. `*.env.make` files are gitignored. They are separate from the `.env` file that Docker Compose uses.

If neither `AWS_ACCOUNT_ID` nor `REGISTRY` is set, `make` looks up the account with `aws sts get-caller-identity`. Recipes run in a non-interactive bash shell, so they can't see shell aliases or functions for `aws`. If you need one, set `AWS` to a command that works in that shell.

Each image gets three tags: the current branch, `git_<sha>` and `by_<user>`. Builds use `--pull --no-cache` by default. You can override these settings and the target location:

```bash
make push IMAGE=... BRANCH=main SHA=abc1234 WHO=someone REGION=eu-west-2 REGISTRY=... FRESH=0
```

`FRESH=0` makes the build reuse cached layers and local base images. `REGION` defaults to `eu-west-1`.
