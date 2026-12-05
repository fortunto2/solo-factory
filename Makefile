.PHONY: plugin-link plugin-publish clawhub-publish clawhub-publish-all publish-all test test-verbose test-triggers test-skills doctor new-skill hooks help

plugin-link: ## Link solo-factory as live plugin (dev mode — edit files, instant updates)
	@bash scripts/link-plugin.sh

plugin-publish: ## Push + reinstall Claude Code plugin globally
	@git push
	@cd "$${CLAUDE_CONFIG_DIR:-$$HOME/.claude}/plugins/marketplaces/solo" && git fetch origin && git reset --hard origin/main
	@CLAUDECODE= claude plugin install solo@solo --scope user 2>/dev/null; CLAUDECODE= claude plugin update solo@solo
	@bash scripts/link-plugin.sh
	@echo "Done. Restart Claude Code session."

clawhub-publish: ## Publish one skill to ClawHub (S=skill-name, e.g. S=research)
	@test -n "$(S)" || (echo "Usage: make clawhub-publish S=research" && exit 1)
	@version=$$(grep -A3 'metadata:' skills/$(S)/SKILL.md | grep 'version:' | sed 's/.*version: *"\(.*\)"/\1/' | head -1); \
	 test -n "$$version" || version="1.0.0"; \
	 echo "Publishing solo-$(S)@$$version to ClawHub..."; \
	 pnpm dlx clawhub@latest publish "$$(pwd)/skills/$(S)" --slug solo-$(S) --version $$version --changelog "$(MSG)"

clawhub-publish-all: ## Publish all skills to ClawHub (slow — 3s delay per skill, rate limit ~5/hour for new)
	@for dir in skills/*/; do \
	   name=$$(basename "$$dir"); \
	   version=$$(grep -A3 'metadata:' "$$dir/SKILL.md" | grep 'version:' | sed 's/.*version: *"\(.*\)"/\1/' | head -1); \
	   test -n "$$version" || version="1.0.0"; \
	   echo -n "solo-$$name@$$version... "; \
	   pnpm dlx clawhub@latest publish "$$(pwd)/$$dir" --slug "solo-$$name" --version "$$version" --changelog "Update" 2>&1 | grep -oE '(OK\. Published|Rate limit|already exists|Error).*' | head -1; \
	   sleep 3; \
	 done

clawhub-publish-remaining: ## Publish only unpublished skills to ClawHub (checks registry first)
	@echo "Checking published skills..."; \
	 published=$$(pnpm dlx clawhub@latest search "solo-" 2>/dev/null | grep -oE 'solo-[a-z-]+' | sort -u); \
	 for dir in skills/*/; do \
	   name=$$(basename "$$dir"); \
	   if echo "$$published" | grep -q "^solo-$$name$$"; then \
	     echo "skip solo-$$name (already published)"; \
	   else \
	     version=$$(grep -A3 'metadata:' "$$dir/SKILL.md" | grep 'version:' | sed 's/.*version: *"\(.*\)"/\1/' | head -1); \
	     test -n "$$version" || version="1.0.0"; \
	     echo -n "NEW solo-$$name@$$version... "; \
	     pnpm dlx clawhub@latest publish "$$(pwd)/$$dir" --slug "solo-$$name" --version "$$version" --changelog "Initial publish" 2>&1 | grep -oE '(OK\. Published|Rate limit|Error).*' | head -1; \
	     sleep 3; \
	   fi; \
	 done

publish-all: plugin-publish clawhub-publish-all ## Publish to ALL registries (Claude Code + ClawHub)

evolve: ## Show evolution log (factory defects from retros + codex critiques)
	@cat ~/.solo/evolution.md 2>/dev/null || echo "No evolution log yet. Run a pipeline with retro to generate."

evolve-apply: ## Apply evolution fixes to solo-factory (interactive Claude session)
	@UNFIXED=$$(grep -c "DEFECT:.*[^F]$$" ~/.solo/evolution.md 2>/dev/null | grep -v "FIXED" || echo "0"); \
	echo "Unfixed defects: $$UNFIXED"; \
	echo ""; \
	cd $(SOLO_FACTORY) && claude --dangerously-skip-permissions -p "Read ~/.solo/evolution.md. Find all DEFECT entries NOT marked FIXED. For each: apply the fix described, test it works, mark as FIXED in evolution.md. Focus on skills/ and scripts/ files. Run make test after each fix. Commit each fix separately."

evolve-auto: ## Auto-apply evolution fixes (non-interactive, bighead-style)
	@cd $(SOLO_FACTORY) && claude --dangerously-skip-permissions --print -p \
		"Read ~/.solo/evolution.md. Apply ALL unfixed DEFECT entries to solo-factory. For each: 1) apply fix 2) run make test 3) mark FIXED in evolution.md 4) git commit. Output <solo:done/> when all fixed." \
		2>&1 | tail -20

verify: ## Verify changed files (fast: syntax + lint)
	@python3 scripts/solo-verify

verify-full: ## Verify changed files (full: + types + tests)
	@python3 scripts/solo-verify --full

test-sensors: ## Run sensor/harness acceptance tests only
	@bats tests/sensors.bats

test: ## Run all tests (BATS + trigger validation)
	@bats tests/
	@python3 scripts/validate_triggers.py

sensor-contract:  ## Does every sensor obey the published skip contract?
	python3 scripts/check-sensor-contract

mutants:  ## Which tests never fail? (F=script T=testfile)
	@test -n "$(F)" || (echo "Usage: make mutants F=scripts/check-shippable T=tests/shippable.bats" && exit 1)
	python3 scripts/mutate $(F) $(T)

shippable:  ## Is the committed work actually installable by anyone?
	python3 scripts/check-shippable

fixtures-published:  ## Does the pack a stranger fetches match the one we verified
	python3 scripts/check-fixtures --published

agents-check:  ## Agent frontmatter — name matches file, description, tools, model
	python3 scripts/check-agents

env-calls:  ## Every call the environment can redirect, and whether it defends
	python3 scripts/list-env-sensitive-calls

witness:  ## Did a tightened rule get repaired, or the test weakened? (see --help)
	@echo "usage: python3 scripts/witness --subject <impl> --test <file> --name <test> --guard <line>"
	@python3 scripts/witness --help 2>&1 | tail -n +2

rules-budget:  ## What the always-loaded rules cost every session
	python3 scripts/check-rules-budget

blind-spots:  ## Plant known defects and count what the verifier misses
	python3 scripts/measure-blind-spots

test-vacuous:  ## Find tests that assert only absence
	@# No glob here: the script owns the selector. A hand-written one agreed
	@# with it on today's files and diverged on the first .spec.ts anyone adds.
	python3 scripts/check-vacuous-tests

test-bats: ## Run BATS tests only
	@bats tests/

promises: ## Every published promise names the test that pins it
	@# Prose is not executable. Six checkers existed and none verified that a
	@# promise had a test at all — measured cost: a pause that never paused, a
	@# circuit breaker nothing acted on, and a receipt section suppressible in
	@# silence, each a promise pinned by nothing.
	python3 scripts/check-promises

test-fast: ## Run BATS tests file-by-file, concurrently (76s vs 211s serial)
	@python3 scripts/run-tests --exclude blind_spots

test-verbose: ## Run BATS tests with verbose output
	@bats --verbose-run tests/

test-triggers: ## Run skill trigger validation
	@python3 scripts/validate_triggers.py

test-skills: ## Validate skill frontmatter (name, description, version)
	@python3 scripts/check_skills.py

doctor: ## Check this machine serves skills/rules from the repo (symlinks, no duplicates)
	@bash scripts/doctor.sh

new-skill: ## Scaffold a new skill in the repo (S=skill-name)
	@test -n "$(S)" || (echo "Usage: make new-skill S=play-billing" && exit 1)
	@bash scripts/new-skill.sh $(S)

apple-skills: ## Export Apple's own agent skills from the installed Xcode into ~/.agents/skills
	@# They are plain Agent-Skills folders, so they work in any agent — not only
	@# Xcode's assistant. Re-run after each Xcode update: they track the SDK.
	@# Xcode 26.6 exports nothing; 27.0 beta 2 exports ten. A beta alongside the
	@# release is not the active toolchain — scope it with DEVELOPER_DIR.
	@bash scripts/sync-apple-skills.sh

apple-skills-check: ## What an export would bring, without writing anything
	@bash scripts/sync-apple-skills.sh --dry-run

hooks: ## Install pre-commit hooks
	@uvx pre-commit install
	@echo "Pre-commit hooks installed."

factory-critique: ## Run Codex factory critique on a project (P=project)
	@bash scripts/solo-codex.sh $(P) --factory

approve-install: ## Build the human-approval window (tools/approve: details + Touch ID/password) into ~/.solo/bin/approve
	mkdir -p $(HOME)/.solo/bin && xcrun swiftc -O tools/approve/approve.swift -o $(HOME)/.solo/bin/approve && codesign --force --sign - $(HOME)/.solo/bin/approve

help: ## Show available commands
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'
