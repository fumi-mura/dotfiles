# Added by Kiro CLI
# case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="${PATH:+$PATH:}$HOME/.local/bin" ;; esac

# Terminal
source ~/.zsh/git-prompt.sh
GIT_PS1_SHOWDIRTYSTATE=true
GIT_PS1_SHOWUNTRACKEDFILES=true
GIT_PS1_SHOWSTASHSTATE=true
GIT_PS1_SHOWUPSTREAM=auto
setopt PROMPT_SUBST ; PS1='%F{cyan}Fumis MBA%f %~ %F{red}$(__git_ps1 "(%s)")%f \$ '

# Claude
## 個人アカウント。~/.claude で個人アカウントにログインしていて、dotfiles のリンクもそこに張るので、設定フォルダを分けない
alias claude-personal='claude'

## チームアカウント
alias claude-team='CLAUDE_CONFIG_DIR=~/.claude-team claude'

## デスクトップアプリ
alias claude-app-personal='open -n -a Claude'

claude-app-aillis() {
  local dir="$HOME/Library/Application Support/Claude-Aillis"
  if pgrep -f "user-data-dir=$dir" >/dev/null; then
    echo "aillis用はすでに起動中です"
    return
  fi
  open -n -a Claude --args --user-data-dir="$dir"
}

# Git
export PATH=/usr/local/bin/git:$PATH

# direnv
eval "$(direnv hook zsh)"

# mise
eval "$(mise activate zsh)"

# Node
export PATH=$HOME/.nodebrew/current/bin:$PATH

# Ruby
eval "$(rbenv init - zsh)"

# aqua
export PATH="${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}/bin:$PATH"

# tfenv
# HashiCorp の署名鍵漏洩のおそれ (HCSEC-2026-64) の調査が終わるまで、未導入の版を自動で取ってこない
export TFENV_AUTO_INSTALL=false

export PATH="$HOME/Program/polyshot/Scripts:$PATH"

# Alias
## Linux
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias ll='ls -la -G'
## Git
alias g='git'
alias ga='git add'
alias gb='git branch'
alias gch='git checkout'
alias gc='git commit -m'
alias gca='git commit --amend -m'
alias gst='git status'
alias gsw='git switch'
alias gswc='git switch -c'
alias gp='git pull'
alias gd='git diff'
alias gl='git log --oneline --graph --decorate'
gmnew() {
  if [ -z "$1" ]; then
    echo "usage: gmnew branch-name-1"
    return 1
  fi

  git switch main && git pull origin main && git switch -c "feature/$1"
}

## Docker
alias d='docker'
alias de='docker exec -it'
alias dil='docker image ls'
alias drm='docker rm'
alias dpa='docker ps -a'
alias dc='docker-compose'
alias dcu='docker compose up'
alias dcud='docker compose up -d'
alias dip='docker image prune'
alias dcp='docker container prune'
alias dsp='docker system prune --volumes'
## Terraform
alias tf='terraform'
alias tfi='terraform init'
alias tfp='terraform plan'
alias tfpt='terraform plan -target'
alias tfa='terraform apply'
alias tfat='terraform apply -target'
## Terragrunt
alias tg='terragrunt'
alias tgi='terragrunt init --backend-bootstrap'
alias tgf='terragrunt hclfmt'
alias tgap='terragrunt run-all plan'
alias tgaa='terragrunt run-all apply'

autoload -Uz compinit && compinit

# Figxit: Kiro CLI 3.0 で廃止された補完ポップアップの代わり
[[ -x /Applications/Figxit.app/Contents/MacOS/figxit-engine ]] && eval "$('/Applications/Figxit.app/Contents/MacOS/figxit-engine' init zsh)"

# 他のプラグインが定義した widget もハイライト対象にするため、最後に読み込む
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
