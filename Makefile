RECON_DB_HOST ?= 127.0.0.1
RECON_DB_PORT ?= 5432
RECON_DB_USER ?= $(shell id -un)
PYTHON ?= python3
CUSTOMERS ?= 5000
SEED ?= 20261116
GENERATOR_FLAGS ?=
RULES ?= v2
LIMITS ?= 0
SCALE_STATEMENT_TIMEOUT_MS ?= 60000
SCALE_SQL = 00_setup.sql 09_scale_load.psql 02_stage.sql 03_model.sql 04_reconcile.sql \
	15_export_v1.psql 14_annual_normalization.sql 08_retention.sql 10_scale_audit.sql 11_scale_export.psql

PSQL_RECON = psql -X -v ON_ERROR_STOP=1 -h "$(RECON_DB_HOST)" -p "$(RECON_DB_PORT)" -U "$(RECON_DB_USER)"

.PHONY: verify-files check-local init build scale check-controls score figures

verify-files:
	shasum -a 256 -c config/file-checksums.sha256

check-local:
	@case "$(RECON_DB_HOST)" in 127.0.0.1|localhost|::1) ;; *) printf '%s\n' 'Use a localhost PostgreSQL server for these demo targets.' >&2; exit 1;; esac

init: check-local
	@for db in subscription_recon subscription_recon_scale; do \
		present=$$($(PSQL_RECON) -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname = '$$db'") || exit $$?; \
		if [ "$$present" != 1 ]; then \
			createdb -h "$(RECON_DB_HOST)" -p "$(RECON_DB_PORT)" -U "$(RECON_DB_USER)" "$$db" || exit $$?; \
		fi; \
	done

build: check-local
	mkdir -p results
	$(PSQL_RECON) -d subscription_recon -f sql/00_setup.sql -f sql/01_load.psql \
		-f sql/02_stage.sql -f sql/03_model.sql -f sql/04_reconcile.sql \
		-f sql/05_assert.sql -f sql/08_retention.sql -f sql/06_export.psql

scale: check-local
	@case "$(RULES)" in v1|v2) ;; *) printf '%s\n' 'Use RULES=v1 or RULES=v2.' >&2; exit 1;; esac
	@case "$(LIMITS)" in 0|1) ;; *) printf '%s\n' 'Use LIMITS=0 or LIMITS=1.' >&2; exit 1;; esac
	@case "$(SCALE_STATEMENT_TIMEOUT_MS)" in ''|*[!0-9]*) printf '%s\n' 'Use a positive integer timeout in milliseconds.' >&2; exit 1;; esac
	@test "$(SCALE_STATEMENT_TIMEOUT_MS)" -gt 0 || { printf '%s\n' 'The timeout must be greater than zero.' >&2; exit 1; }
	rm -f results/scale/audit_run.txt
	mkdir -p results/scale
	$(PYTHON) scripts/generate_scale.py --customers "$(CUSTOMERS)" --seed "$(SEED)" --output data/generated $(GENERATOR_FLAGS)
	@if [ "$(LIMITS)" = 1 ]; then \
		$(PYTHON) scripts/inject_limits.py --seed "$(SEED)" --input data/generated; \
	fi
	@for file in $(SCALE_SQL); do \
		if [ "$$file" = 14_annual_normalization.sql ] && [ "$(RULES)" = v1 ]; then continue; fi; \
		printf '==> %s\n' "$$file"; \
		PGOPTIONS="$${PGOPTIONS:+$$PGOPTIONS }-c statement_timeout=$(SCALE_STATEMENT_TIMEOUT_MS)" \
			$(PSQL_RECON) -d subscription_recon_scale -f "sql/$$file" || exit $$?; \
	done
	printf '%s\n' '$(RULES)' > results/scale/audit_run.txt

check-controls: check-local
	@test -f results/scale/audit_run.txt || { printf '%s\n' 'Run make scale successfully before checking controls.' >&2; exit 1; }
	$(PSQL_RECON) -d subscription_recon_scale -f sql/13_check_scale_controls.psql

score:
	$(PYTHON) scripts/score_audit.py

figures:
	$(PYTHON) scripts/plot_reconciliation.py --month 2025-02-28
