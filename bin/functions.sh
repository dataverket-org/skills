# shellcheck shell=bash
#
# Shared by the scripts in bin/. Sourced, never run.
#
# The repo is authoritative: a symlink into it whose skill is gone is stale.
# Agents read ~/.claude/skills (Claude Code) and ~/.agents/skills (others).
#

# macOS's /bin/bash is 3.2, and env finds it when Homebrew's bin is not first
# in PATH. This block itself runs in bash 3.2.
if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 502 )); then
	cat >&2 <<EOF
${0##*/}: needs bash 5.2 or newer, but runs in $BASH $BASH_VERSION.
Install a newer bash (on macOS: brew install bash) and put its directory
before /bin in PATH, so that "#!/usr/bin/env bash" finds it.
EOF
	exit 1
fi

# git reads these before its configuration, and they name another repository.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
# git status then leaves the index file as it is.
export GIT_OPTIONAL_LOCKS=0

repo="$(cd "${BASH_SOURCE[0]%/*}/.." && pwd)" || return $?
targets=("$HOME/.claude/skills" "$HOME/.agents/skills")

#
# Prints a log message.
#
function log()
{
	echo ">>> $1"
}

#
# Prints a warning message.
#
function warn()
{
	echo "*** $1" >&2
}

#
# Prints an error message.
#
function error()
{
	echo "!!! $1" >&2
}

#
# Prints an error message and exits.
#
function fail()
{
	error "$*"
	exit 1
}

#
# Checks that every named tool is on PATH.
#
function check_tools()
{
	local tool

	for tool in "$@"; do
		command -v "$tool" >/dev/null && continue
		error "Could not find $tool, which this task needs!"
		return 1
	done
}

#
# Checks that git is 2.34 or newer, the first to verify an SSH signature.
#
function check_git()
{
	local words major minor

	read -r -a words < <(git --version)
	IFS=. read -r major minor _ <<< "${words[2]}"
	if (( major * 100 + minor < 234 )); then
		error "Needs git 2.34 or newer, but found ${words[2]}!"
		return 1
	fi
}

#
# Runs git in the repo.
#
function repo_git()
{
	git -C "$repo" "$@"
}

#
# Prints the skill names in the repo, one per line.
#
function skills()
{
	local dir

	for dir in "$repo"/*/; do
		dir="${dir%/}"
		[[ -f "$dir/SKILL.md" ]] && echo "${dir##*/}"
	done
	return 0
}

#
# Prints the names of the skills whose SKILL.md git tracks, one per line.
#
function tracked_skills()
{
	local files file

	files="$(repo_git ls-files -- ':(glob)*/SKILL.md')" || return $?
	[[ -n "$files" ]] || return 0

	while IFS= read -r file; do
		echo "${file%/SKILL.md}"
	done <<< "$files"
}

#
# Sets tracked to the names of the skills whose SKILL.md git tracks.
#
function load_tracked()
{
	local found

	tracked=()
	found="$(tracked_skills)" || return $?
	[[ -n "$found" ]] && mapfile -t tracked <<< "$found"
	return 0
}

#
# Prints the changed tracked files, of the repo or under the given paths.
#
function changes()
{
	repo_git status --porcelain --untracked-files=no -- "$@"
}

#
# Prints the untracked and the ignored files under the given paths.
#
function strays()
{
	local found line

	found="$(repo_git status --porcelain --ignored --untracked-files=all \
	                  -- "$@")" || return $?

	while IFS= read -r line; do
		[[ "$line" == [?!]* ]] && echo "$line"
	done <<< "$found"
	return 0
}

#
# Prints the tracked files, of the repo or under the given paths, whose
# changes git status leaves out: those flagged assume-unchanged, which
# ls-files -v tags in lower case, or skip-worktree, which it tags S.
#
function hidden()
{
	local found line

	found="$(repo_git ls-files -v -- "$@")" || return $?

	while IFS= read -r line; do
		[[ "$line" == [S[:lower:]]\ * ]] && echo "${line#? }"
	done <<< "$found"
	return 0
}

#
# Checks that the checkout is on main, with no tracked file changed and no
# untracked or ignored file inside a tracked skill. The configuration is
# checked before git status runs, which runs the command in core.fsmonitor.
#
function check_checkout()
{
	local clear="git update-index --no-assume-unchanged --no-skip-worktree"
	local branch found

	check_config || return $?

	branch="$(repo_git symbolic-ref --quiet HEAD)"
	if [[ "$branch" != refs/heads/main ]]; then
		branch="${branch#refs/heads/}"
		error "$repo is on ${branch:-a detached head}, not on main."
		error "Go back to it: git -C $repo switch main"
		return 1
	fi

	found="$(hidden .)" || return $?
	if [[ -n "$found" ]]; then
		error "Files in $repo are flagged so that git leaves their"
		error "changes out of its status:"
		echo "$found" >&2
		error "Clear the flags of each:"
		error "  $clear <file>"
		return 1
	fi

	found="$(changes .)" || return $?
	if [[ -n "$found" ]]; then
		error "Tracked files are changed in $repo:"
		echo "$found" >&2
		error "Commit them on a branch and merge it, or restore them."
		return 1
	fi

	load_tracked || return $?
	(( ${#tracked[@]} > 0 )) || return 0

	found="$(strays "${tracked[@]}")" || return $?
	if [[ -n "$found" ]]; then
		error "Skill folders in $repo hold untracked or ignored files:"
		echo "$found" >&2
		error "Remove them, or commit them on a branch and merge it."
		return 1
	fi
}

#
# Checks that nothing but git's system and global configuration sets what
# the guard's view of the checkout depends on: the gpg section, which
# signature checking reads (gpg.format, gpg.program, gpg.<format>.program,
# gpg.minTrustLevel, gpg.ssh.allowedSignersFile, gpg.ssh.revocationFile and
# gpg.ssh.defaultKeyCommand in git 2.56), core.worktree, which names the
# files git status compares, and core.fsmonitor, a command git status runs.
# The scopes refused are the checkout's (local, worktree) and the command's
# (GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, git -c).
#
function check_config()
{
	local watched='^(gpg\..*|core\.(worktree|fsmonitor))$'
	local found code scope key
	local keys=()

	found="$(repo_git config --show-scope --includes --name-only \
	                  --get-regexp "$watched")"
	code=$?
	# git config exits with 1 when no key matches.
	if (( code > 1 )); then
		error "Could not read git's configuration for $repo!"
		return "$code"
	fi

	while IFS=$'\t' read -r scope key; do
		case "$scope" in
			local|worktree|command)	keys+=("$key, $scope") ;;
		esac
	done <<< "$found"

	if (( ${#keys[@]} > 0 )); then
		error "Set outside git's global configuration:"
		for key in "${keys[@]}"; do
			error "  $key"
		done
		error "These change what the guard sees of $repo,"
		error "so only the global configuration may set them. Unset:"
		error "  local, worktree: git config --local --unset <key>"
		error "  command: the GIT_CONFIG_* variables of the environment"
		return 1
	fi
}

#
# Prints the path of the allowed signers file in git's global configuration.
#
function allowed_signers()
{
	local key="gpg.ssh.allowedSignersFile"
	local config="${XDG_CONFIG_HOME:-$HOME/.config}"
	local file

	file="$(git config --global --includes --type=path --get "$key")"

	# git resolves a relative path against the top of the working tree.
	if [[ -n "$file" && ( "$file" != /* || "$file" == "$repo"/* ) ]]; then
		error "The allowed signers file $file is inside the checkout,"
		error "where a commit can change it. Name one outside it."
		return 1
	fi

	[[ -f "$file" ]] && { echo "$file"; return; }

	if   [[ -n "$file" ]]; then
		error "The allowed signers file $file does not exist."
	elif git config --system --get "$key" >/dev/null 2>&1; then
		error "An allowed signers file is named in git's system"
		error "configuration only. The guard reads the global one."
	else
		error "No allowed signers file is configured."
	fi
	file="${file:-$config/git/allowed_signers}"

	error "Without one git reports every SSH signature as missing."
	error "List the keys you trust and name the list globally:"
	error "  mkdir -p \"${file%/*}\""
	error "  echo '<email> <public key>' >> \"$file\""
	error "  git config --global $key \"$file\""
	error "README.md in $repo says which keys, under \"The guard\"."
	return 1
}

#
# Prints the format of a commit's signature: ssh, x509 or openpgp. Prints
# nothing for a commit without one.
#
function signature_format()
{
	local commit="$1"
	local object line

	object="$(repo_git cat-file commit "$commit")" || return $?

	while IFS= read -r line; do
		[[ -z "$line" ]] && break
		case "$line" in
			gpgsig*"BEGIN SSH SIG"*)	echo ssh;     break ;;
			gpgsig*"BEGIN SIGNED "*)	echo x509;    break ;;
			gpgsig*)			echo openpgp; break ;;
		esac
	done <<< "$object"
}

#
# Prints the newest of the 50 commits before one, along first parents,
# whose signature git reports as good and trusted.
#
function last_verified()
{
	local commit="$1"
	local verdict

	while read -r commit verdict; do
		[[ "$verdict" == G ]] || continue
		echo "$commit"
		break
	done < <(repo_git log -50 --first-parent --format='%H %G?' \
	                  "$commit" 2>/dev/null)
}

#
# Says that a commit is not signed, and what to do: for the head of main,
# or for the head fetched from the remote branch named.
#
function refuse_unsigned()
{
	local commit="$1"
	local remote="$2"
	local short="${commit:0:12}"
	local last

	error "The commit $short is not signed."
	if [[ -n "$remote" ]]; then
		error "It is the head of $remote, so the fix is on that side."
		error "Review it, merge it here with a signed merge commit of"
		error "your own, and push that:"
		error "  git merge --no-ff -S $short"
		error "  git push ${remote%%/*} main"
		return 1
	fi

	last="$(last_verified "$commit")"
	last="${last:0:12}"
	error "A fast-forward to an agent's commit leaves main like this."
	error "Move main back to ${last:-the last signed commit}, then merge"
	error "with a signed merge commit of your own:"
	error "  git reset --keep ${last:-<the last signed commit>}"
	error "  git merge --no-ff -S $short"
	return 1
}

#
# Says that a commit is signed by a key that is not listed, and by which.
#
function refuse_unlisted()
{
	local commit="$1"
	local signers="$2"
	local key

	key="$(repo_git log -1 --format='%GF' "$commit")"
	[[ -n "$key" ]] || key="$(repo_git log -1 --format='%GK' "$commit")"

	error "The commit ${commit:0:12} is signed by a key that is not listed:"
	error "  $key"
	[[ -n "$signers" ]] && error "The list is $signers."
	error "Compare it with your keys. List it only if it is yours."
	return 1
}

#
# Checks that git reports a commit's signature as good and trusted. A second
# argument names the remote branch the commit was fetched as the head of.
#
function check_signature()
{
	local remote="$2"
	local commit format signers program

	check_config || return $?

	commit="$(repo_git rev-parse --verify --quiet "$1^{commit}")"
	if [[ -z "$commit" ]]; then
		error "$1 is not a commit in $repo."
		return 1
	fi

	format="$(signature_format "$commit")" || return $?
	case "$format" in
		"")	refuse_unsigned "$commit" "$remote" || return $? ;;
		ssh)
			program="$(git config --global --includes --type=path \
			               --get gpg.ssh.program)"
			check_tools "${program:-ssh-keygen}" || return $?
			signers="$(allowed_signers)"         || return $?
			;;
	esac

	case "$(repo_git log -1 --format='%G?' "$commit")" in
		G)	return 0 ;;
		U|E)	refuse_unlisted "$commit" "$signers" || return $? ;;
	esac

	error "The signature of ${commit:0:12} does not verify."
	return 1
}

#
# The guard every task that installs runs first: the checkout is on a clean
# main and its head carries a good signature by a listed key.
#
function guard()
{
	check_checkout        || return $?
	check_signature HEAD  || return $?
}

#
# Prints the state of <target>/<name>: ok, missing, stale, foreign or dir.
#
function status()
{
	local target="$1"
	local name="$2"
	local link="$target/$name"

	if [[ -L "$link" ]]; then
		case "$(readlink "$link")" in
			"$repo/$name")
				if   [[ -f "$repo/$name/SKILL.md" ]]; then echo ok
				else echo stale
				fi
				;;
			"$repo"/*)	echo stale ;;
			*)		echo foreign ;;
		esac
	elif [[ -e "$link" ]]; then echo dir
	else echo missing
	fi
}

#
# Prints the skills in the repo, the skills load_tracked found and any
# target entries that link into the repo.
#
function names()
{
	local target link

	skills
	(( ${#tracked[@]} > 0 )) && printf '%s\n' "${tracked[@]}"
	for target in "${targets[@]}"; do
		for link in "$target"/*; do
			[[ -L "$link" ]] || continue
			case "$(readlink "$link")" in
				"$repo"/*)	echo "${link##*/}" ;;
			esac
		done
	done
}
