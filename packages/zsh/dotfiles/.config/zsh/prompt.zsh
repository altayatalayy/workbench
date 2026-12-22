setopt prompt_subst

git_branch() {
    # A bare repository has a HEAD but no checked-out branch.
    git rev-parse --show-toplevel >/dev/null 2>&1 || return 1
    git symbolic-ref --quiet --short HEAD 2>/dev/null
}

set_prompt() {
    prompt_branch=$(git_branch) || prompt_branch=
    PROMPT='%B%(?.%F{#31748f}➜.%F{#eb6f92}➜)%f  '
    if [[ -n $VIRTUAL_ENV ]]; then
        PROMPT+='(${VIRTUAL_ENV:t}) '
    fi

    if [[ -n $prompt_branch ]]; then
        # Escape prompt sequences in branch names.
        prompt_branch=${prompt_branch//\%/%%}
        PROMPT+='%F{#31748f}%1~ %f%F{#9ccfd8}git:(%F{#eb6f92}${prompt_branch}%F{#9ccfd8})'
    else
        PROMPT+='%F{#9ccfd8}%1~'
    fi
    PROMPT+='%f%b '
}
precmd_functions+=(set_prompt)
