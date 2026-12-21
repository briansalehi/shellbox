scripts := $(subst scripts/,,$(wildcard scripts/*))
aliases := $(subst aliases/,,$(wildcard aliases/*))
services := $(subst services/,,$(wildcard services/*))
skills := $(subst skills/,,$(wildcard skills/*))

# symlinked configs: each entry is <repo path>:<path under $HOME>
config_bash := bash/bashrc:.bashrc
config_tmux := tmux/tmux.conf:.tmux.conf
config_nvim := nvim:.config/nvim
config_mutt := mutt:.config/mutt
config_msmtp := msmtp/msmtprc:.config/msmtp/config
config_ssh := ssh/rc:.ssh/rc
config_llvm := llvm/clang-format:.clang-format
config_gnupg := gnupg/gpg-agent.conf:.gnupg/gpg-agent.conf
config_git := git/config:.config/git/config git/attributes:.config/git/attributes
config_bat := bat/syntaxes:.config/bat/syntaxes
config_models := models:.config/models
config_opencode := opencode/opencode.jsonc:.config/opencode/opencode.jsonc opencode/tui.json:.config/opencode/tui.json opencode/tui-plugins:.config/opencode/tui-plugins
config_kitty := kitty/kitty.conf:.config/kitty/kitty.conf
config_iamb := iamb/config.toml:.config/iamb/config.toml
config_agy := agy/settings.json:.gemini/antigravity-cli/settings.json agy/keybindings.json:.gemini/antigravity-cli/keybindings.json
configs := $(sort $(patsubst config_%,%,$(filter config_%,$(.VARIABLES))))

.PHONY: help all remove test scripts aliases services skills configs $(configs) script_notice alias_notice service_notice skill_notice config_notice

# $(call list,<title>,<targets>)
list = tput setaf 2; tput bold; echo "$(1):"; tput sgr0; tput setaf 3; echo $(2) | tr ' ' '\n' | column; tput sgr0; echo

help:
	@$(call list,Groups,all scripts aliases services skills configs test)
	@$(call list,Scripts,$(scripts))
	@$(call list,Aliases,$(aliases))
	@$(call list,Services,$(services))
	@$(call list,Skills,$(skills))
	@$(call list,Configs,$(configs))
	@tput setaf 6
	@tput bold
	@echo "make <target>"
	@tput sgr0
	@echo

all: $(scripts) $(aliases) $(services) $(skills) script_notice alias_notice

scripts: $(scripts)

$(scripts): script_notice
	mkdir --parents /usr/local/bin
	cp scripts/$@ /usr/local/bin

services: $(services)

$(services): service_notice
	sudo cp services/$@ /usr/local/bin
	sudo cp systemd/$@.timer /usr/lib/systemd/system/
	sudo cp systemd/$@.service /usr/lib/systemd/system/

aliases: $(aliases)

$(aliases): alias_notice
	mkdir --parents $(HOME)/.bash_tools
	cp aliases/$@ $(HOME)/.bash_tools

skills: $(skills)

# symlinked, not copied: a skill is edited in place while it is in use
$(skills): skill_notice
	mkdir --parents $(HOME)/.claude/skills
	ln --symbolic --force --no-dereference $(CURDIR)/skills/$@ $(HOME)/.claude/skills/$@

configs: $(configs)

# symlinked, not copied: edits here change the live config.
# An existing file or symlink is replaced, an existing directory is left alone.
$(configs): config_notice
	@for entry in $(config_$@); do \
		source="$(CURDIR)/$${entry%%:*}"; \
		target="$(HOME)/$${entry#*:}"; \
		if [ -d "$$target" ] && [ ! -L "$$target" ]; then \
			echo "$$target is a directory, move it away first" >&2; exit 1; \
		fi; \
		mkdir --parents "$$(dirname "$$target")"; \
		ln --symbolic --force --no-dereference --verbose "$$source" "$$target" || exit 1; \
	done

script_notice:
	@tput setaf 3
	@tput bold
	@echo 'Add `/usr/local/bin` to your PATH:'
	@echo
	@tput setaf 6
	@echo 'include_path /usr/local/bin'
	@tput sgr0
	@echo

alias_notice:
	@tput setaf 3
	@tput bold
	@echo 'Add the following line in your `~/.bashrc` file:'
	@echo
	@tput setaf 6
	@echo 'for tool in ~/.bash_tools/*; do source $$tool; done'
	@tput sgr0
	@echo

skill_notice:
	@tput setaf 3
	@tput bold
	@echo 'Skills are symlinked into `~/.claude/skills`, so edits here are live.'
	@echo 'List them from a session with:'
	@echo
	@tput setaf 6
	@echo '/skills'
	@tput sgr0
	@echo

config_notice:
	@tput setaf 3
	@tput bold
	@echo 'Configs are symlinked into your home directory, so edits here are live.'
	@echo 'After linking gnupg or bat, run:'
	@echo
	@tput setaf 6
	@echo 'gpgconf --reload gpg-agent'
	@echo 'bat cache --build'
	@tput sgr0
	@echo

service_notice:
	@tput setaf 3
	@tput bold
	@echo 'Reload systemd configuration and enable your services:'
	@echo
	@tput setaf 6
	@echo 'sudo systemctl daemon-reload'
	@echo 'sudo systemctl enable --now <service>'
	@tput sgr0
	@echo

test:
	shellcheck $(shell grep -L "^#!.*python" $(wildcard scripts/*) $(wildcard aliases/*) $(wildcard services/*))
