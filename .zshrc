# .zshrc

# ignore EOF
setopt ignore_eof

# -----------------------------
# general settings
## key bindings
bindkey -e
bindkey '^R' history-incremental-search-backward
bindkey '^S' history-incremental-search-forward

## autoload
autoload -Uz compinit ; compinit
zstyle ':completion:*:default' menu select=2
autoload -Uz colors ; colors

## prompt
PROMPT='%F{green}%~%f%F{red}$(__display_git_ps1)%f $ '
function __display_git_ps1() {
  if type __git_ps1 > /dev/null 2>&1; then
    __git_ps1 " %s"
  fi
}

function __set_tmux_pane_title() {
  if [[ -n "${TMUX:-}" ]]; then
    print -Pn "\e]2;%~$(__display_git_ps1)\a"
  fi
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd __set_tmux_pane_title
setopt nocorrect
setopt no_correct

# -----------------------------
# variables
## general
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=100000
export LANG=ja_JP.UTF-8
export EDITOR=vim

## colors
export LSCOLORS=Exfxcxdxbxegedabagacad
export LS_COLORS='di=01;34:ln=01;35:so=01;32:ex=01;31:bd=46;34:cd=43;34:su=41;30:sg=46;30:tw=42;30:ow=43;30'

## homebrew
export PATH=/opt/homebrew/bin:$PATH

## golang
export GOPATH=$HOME/go
export PATH=$GOPATH/bin:$PATH

## flutter
export PATH=$HOME/Documents/dev/flutter/bin:$PATH
export PATH="$PATH":"$HOME/.pub-cache/bin"

## rbenv
[[ -d ~/.rbenv  ]] && \
  export PATH=${HOME}/.rbenv/bin:${PATH} && \
  eval "$(rbenv init -)"

# nodenv
export PATH="$HOME/.nodenv/bin:$PATH"
eval "$(nodenv init -)"

# -----------------------------
# options
setopt auto_cd
setopt mark_dirs
# setopt correct
# setopt correct_all
unsetopt correct_all
unsetopt correct
setopt no_beep
setopt nolistbeep
setopt PROMPT_SUBST
source ~/.zsh/.git-prompt.sh
setopt print_eight_bit

## history
setopt hist_no_store
setopt extended_history
setopt inc_append_history
setopt hist_verify
setopt hist_expand
setopt share_history
HISTTIMEFORMAT="%y/%m/%d %T"

# -----------------------------
# aliases
alias ll='ls -lah'
# alias rm='rm -i'
alias cp='cp -i'
alias mv='mv -i'
alias mkdir='mkdir -p'
alias mc='make commit'
alias vi='vim'
alias grep='grep --color'
alias df='df -h'
alias rl='exec $SHELL -l'
alias vs='code .'
# alias cs='cursor .'
# alias vs='cs'
alias dps='docker ps'
alias cg='cd ~/Documents/git'
tmux() {
  if [ "$#" -eq 0 ]; then
    command tmux new-session -A -s default -c "$HOME"
  else
    command tmux "$@"
  fi
}
alias awsl='aws --endpoint-url=http://localhost:4566/'
alias history='history -i'
alias dp='(cg && cd dotfiles/scripts && ./bluetooth_device_connection.sh pair && cd - > /dev/null)'
alias dup='(cg && cd dotfiles/scripts && ./bluetooth_device_connection.sh unpair && cd - > /dev/null)'
alias gip='curl inet-ip.info'
alias lip='ipconfig getifaddr en0 || ipconfig getifaddr en1'

## git
alias g='git'
alias ga='git add .'
alias gb='git branch'
alias gc='git commit'
alias gcp='git cherry-pick'
alias gca='git commit --amend'
alias gl='git log -p --follow'
alias gp='git push'
alias gm='git merge'
alias gco='git checkout'
alias gs='git stash'
alias gsm='git stash push -m'
alias gri='git rebase -i'
alias grc='git rebase --continue'
### need to install ghq and peco: brew install ghq peco
alias r='cd $(ghq list --full-path --exact| peco)'

## docker
alias ds='docker stop'
alias dcs='docker-compose stop'
alias dcu='docker-compose up'

## ruby
alias s='docker compose exec -e RAILS_ENV=test runner bundle exec rspec'
export PATH="/opt/homebrew/opt/mysql@8.0/bin:$PATH"
export PATH="/opt/homebrew/opt/mysql@8.4/bin:$PATH"
export PATH="$HOME/.dotnet/tools:$PATH"

# Added by Antigravity
export PATH="$HOME/.antigravity/antigravity/bin:$PATH"

# Claude

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

alias claude-mem="$HOME/.bun/bin/bun $HOME/.claude/plugins/marketplaces/thedotmack/plugin/scripts/worker-service.cjs"

#export CLAUDE_CODE_NO_FLICKER=1

# ------------

# The next line updates PATH for the Google Cloud SDK.
if [ -f "$HOME/google-cloud-sdk/path.zsh.inc" ]; then . "$HOME/google-cloud-sdk/path.zsh.inc"; fi

# The next line enables shell command completion for gcloud.
if [ -f "$HOME/google-cloud-sdk/completion.zsh.inc" ]; then . "$HOME/google-cloud-sdk/completion.zsh.inc"; fi
export PATH="$HOME/.local/bin:$PATH"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

alias claude-mem="$HOME/.bun/bin/bun $HOME/.claude/plugins/marketplaces/thedotmack/plugin/scripts/worker-service.cjs"

# disable rm
rm() {
  echo "rm is disabled. Please use trash instead." >&2
  return 1
}

autoload -U +X bashcompinit && bashcompinit
complete -o nospace -C /opt/homebrew/bin/terraform terraform
export PATH="/opt/homebrew/opt/curl/bin:$PATH"
# Added by Antigravity CLI installer
export PATH="~/.local/bin:$PATH"