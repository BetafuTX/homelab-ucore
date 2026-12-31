# Use Fresh for "sudoedit FILE", git and friends once Homebrew has installed it.
if [ -z "${EDITOR:-}" ] && [ -x /home/linuxbrew/.linuxbrew/bin/fresh ]; then
    export EDITOR=/home/linuxbrew/.linuxbrew/bin/fresh
fi
