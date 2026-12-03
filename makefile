.PHONY: clone pull up up-backend down logs ps db db-stop status secrets-check help

# Default target folder (relative)
TARGET ?=

DC := infisical secrets-manager run --env=dev -- docker compose

# ---------- Windows portability ----------
# GNU Make on Windows falls back to cmd.exe when sh.exe is not on PATH, which
# breaks POSIX-style recipes. Prefer Git Bash and run every recipe through it.
ifeq ($(OS),Windows_NT)
  GIT_BASH := $(firstword $(wildcard C:/PROGRA~1/Git/bin/bash.exe C:/PROGRA~1/Git/usr/bin/bash.exe C:/PROGRA~2/Git/bin/bash.exe))
  ifeq ($(GIT_BASH),)
    GIT_BASH := bash
  endif
  SHELL := $(GIT_BASH)
else
  GIT_BASH := bash
endif

INFISICAL_CHECK = command -v infisical >/dev/null 2>&1 || { echo "infisical CLI is required; see README"; exit 1; }
SECRETS_CHECK   = infisical secrets-manager run --env=dev -- bash -c 'test -n "$$AUTH_SECRET" && test -n "$$IDENTITY_LINK_HMAC_SECRET" && test -n "$$MEMBERSHIP_INVITATION_HMAC_SECRET" && echo "Infisical secrets OK"'
PRINT_ADMINER   = @echo "Adminer: http://localhost:8080"

help:
	@echo "JiffyCRM Overview"
	@echo ""
	@echo "Usage:"
	@echo "  make clone [TARGET=path]   Clone/update all repos into TARGET (default: parent dir if in overview, else ./JiffyCRM)"
	@echo "  make pull  [TARGET=path]   Pull latest changes in TARGET (default: parent dir if in overview, else ./JiffyCRM)"
	@echo "  make status [TARGET=path]  Git status of all services"
	@echo "  make up                    Start all services with Infisical dev secrets + docker compose"
	@echo "  make up-backend            Start backend services only (no UI)"
	@echo "  make secrets-check         Verify the required Infisical secrets are available"
	@echo "  make down                  Stop all services"
	@echo "  make logs                  Follow service logs"
	@echo "  make ps                    Show service status"
	@echo "  make db                    Start the Adminer database UI on http://localhost:8080"
	@echo "  make db-stop               Stop the Adminer database UI"
	@echo ""
	@echo "Examples:"
	@echo "  make clone"
	@echo "  make clone TARGET=/home/user/projects/JiffyCRM"
	@echo "  make clone TARGET=\"C:/Users/Teracura/Projects/JiffyCRM\""
	@echo "  make pull TARGET=./JiffyCRM"

clone:
	$(GIT_BASH) scripts/clone-all.sh "$(TARGET)"

pull:
	$(GIT_BASH) scripts/pull-all.sh "$(TARGET)"

status:
	$(GIT_BASH) scripts/status.sh "$(TARGET)"

up:
	$(INFISICAL_CHECK)
	$(DC) up --build

up-backend:
	$(INFISICAL_CHECK)
	$(DC) up --build postgres user-postgres user-migrate user identity-postgres identity-link-migrate identity-link membership-postgres membership-migrate membership entity-postgres entity-migrate entity record-postgres record-migrate record-server

secrets-check:
	$(SECRETS_CHECK)

down:
	$(DC) --profile tools down

logs:
	$(DC) logs -f

ps:
	$(DC) ps

db:
	$(DC) --profile tools up -d adminer
	$(PRINT_ADMINER)

db-stop:
	$(DC) --profile tools stop adminer
