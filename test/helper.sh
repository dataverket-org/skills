# shellcheck shell=bash
#
# Sourced first by every test file. Finds shunit2, points HOME and git's
# global configuration at a scratch directory, and builds there a repository
# that holds a copy of bin/, two skills and one commit signed by a throwaway
# key. The tests run that copy, whose functions.sh takes the scratch
# repository as its repo.
#

if [[ -z "$SHUNIT2" ]]; then
	SHUNIT2="$(command -v shunit2)" || SHUNIT2=/usr/share/shunit2/shunit2
fi

if [[ ! -f "$SHUNIT2" ]]; then
	echo "tests: no shunit2 on PATH: install it, or name its file in SHUNIT2" >&2
	exit 1
fi

source_dir="$(cd "${BASH_SOURCE[0]%/*}/.." && pwd)" || exit $?
scratch="$(mktemp -d "${TMPDIR:-/tmp}/skills-test.XXXXXX")" || exit $?
scratch="$(cd "$scratch" && pwd -P)" || exit $?

export HOME="$scratch/home"
export XDG_CONFIG_HOME="$HOME/.config"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
export GIT_CONFIG_NOSYSTEM=1
unset SSH_AUTH_SOCK GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT

real_path="$PATH"
real_git="$(command -v git)" || exit $?

work="$scratch/skills"
signers="$HOME/allowed_signers"
claude="$HOME/.claude/skills"
agents="$HOME/.agents/skills"

#
# Runs git in the scratch repository.
#
function work_git()
{
	git -C "$work" "$@"
}

#
# Writes the global configuration: commits are signed by the listed key and
# the allowed signers file lists it.
#
function write_config()
{
	cat > "$GIT_CONFIG_GLOBAL" <<CONFIG
[user]
	name = Test
	email = test@example.org
	signingkey = $HOME/listed
[commit]
	gpgsign = true
[gpg]
	format = ssh
[gpg "ssh"]
	allowedSignersFile = $signers
[init]
	defaultBranch = main
[advice]
	detachedHead = false
CONFIG
	echo "test@example.org $(< "$HOME/listed.pub")" > "$signers"
}

#
# Builds the scratch repository and empties the agents' folders.
#
function make_repo()
{
	rm -rf "$work" "$HOME/.claude" "$HOME/.agents" || return $?
	git init -q "$work" || return $?
	cp -R "$source_dir/bin" "$work/bin" || return $?
	mkdir -p "$work/alpha" "$work/beta/references" || return $?
	printf -- '---\nname: alpha\ndescription: First\n---\n' \
		> "$work/alpha/SKILL.md"
	printf -- '---\nname: beta\ndescription: Second\n---\n' \
		> "$work/beta/SKILL.md"
	echo "more" > "$work/beta/references/more.md"
	echo ".tmp/" > "$work/.gitignore"
	work_git add -A || return $?
	work_git commit -q -m "two skills" || return $?
}

#
# Commits everything in the scratch repository, signed by the listed key.
#
function commit_signed()
{
	work_git add -A || return $?
	work_git commit -q --allow-empty -m "${1:-signed}" || return $?
}

#
# Commits everything in the scratch repository without a signature.
#
function commit_unsigned()
{
	work_git add -A || return $?
	work_git commit -q --allow-empty --no-gpg-sign -m "${1:-unsigned}" ||
		return $?
}

#
# Commits everything in the scratch repository, signed by the unlisted key.
#
function commit_unlisted()
{
	work_git add -A || return $?
	work_git -c "user.signingkey=$HOME/unlisted" \
		commit -q --allow-empty -m "${1:-unlisted}" || return $?
}

#
# Prints the fingerprint of one of the throwaway keys.
#
function fingerprint()
{
	local words

	read -r -a words < <(ssh-keygen -l -f "$HOME/$1.pub")
	echo "${words[1]}"
}

#
# Runs a script of the scratch repository's bin/. Sets output to what it
# printed on both streams and code to its exit status.
#
function run_script()
{
	output="$("$work/bin/$1" "${@:2}" 2>&1)"
	code=$?
}

#
# Runs the guard of the scratch repository. Sets output and code.
#
function run_guard()
{
	output="$(source "$work/bin/functions.sh" && guard 2>&1)"
	code=$?
}

#
# Asserts that a path is a symlink to a skill of the scratch repository.
#
function assertLinked()
{
	assertEquals "$1 links to $2" "$work/$2" "$(readlink "$1")"
}

#
# Asserts that nothing is at a path, not even a dangling symlink.
#
function assertAbsent()
{
	[[ ! -e "$1" && ! -L "$1" ]]
	assertTrue "$1 is absent" $?
}

function oneTimeSetUp()
{
	mkdir -p "$HOME" || return $?
	ssh-keygen -q -t ed25519 -N '' -C listed   -f "$HOME/listed"   || return $?
	ssh-keygen -q -t ed25519 -N '' -C unlisted -f "$HOME/unlisted" || return $?
}

#
# Puts a git first in PATH that runs a line of sh when one of its arguments
# is the given word, and the real git otherwise.
#
function fake_git()
{
	local word="$1"
	local action="$2"

	mkdir -p "$scratch/fake" || return $?
	cat > "$scratch/fake/git" <<FAKE
#!/bin/sh
for arg in "\$@"; do
	[ "\$arg" = '$word' ] && { $action; }
done
exec "$real_git" "\$@"
FAKE
	chmod +x "$scratch/fake/git" || return $?
	PATH="$scratch/fake:$real_path"
}

function setUp()
{
	write_config || return $?
	make_repo    || return $?
}

function tearDown()
{
	PATH="$real_path"
	unset GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM GIT_DIR
	unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
	export GIT_CONFIG_NOSYSTEM=1
	rm -rf "$scratch/fake"
}

function oneTimeTearDown()
{
	# shunit2 2.1.8 calls this a second time from its exit trap.
	[[ -d "$scratch" ]] || return 0
	rm -rf "$scratch"
}
