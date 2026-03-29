set EDITOR nvim

# pnpm
set -gx PNPM_HOME "/home/patrickm/.local/share/pnpm"
if not string match -q -- $PNPM_HOME $PATH
  set -gx PATH "$PNPM_HOME" $PATH
end
# pnpm end
export PATH="$HOME/.local/bin:$PATH"
