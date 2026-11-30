# shellcheck shell=bash
#
# Shared by bin/list and bin/link. Sourced, never run.
#
# The repo is authoritative: a symlink into it whose skill is gone or not
# tracked by git is stale.
# Agents read ~/.claude/skills (Claude Code) and ~/.agents/skills (others).
#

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
# Prints the names of the skills git tracks, one per line. A skill is tracked
# when its SKILL.md is in the index, committed or not, and is on disk. A
# name with a character outside A-Z a-z 0-9 . _ - is skipped.
#
function skills()
{
	local files file

	files="$(git -C "$repo" ls-files -- ':(glob)*/SKILL.md')" || return $?
	while IFS= read -r file; do
		[[ "$file" == *[!A-Za-z0-9._/-]* ]] && continue
		[[ -f "$repo/$file" ]] && echo "${file%/SKILL.md}"
	done <<< "$files"
	return 0
}

#
# Sets skill_names to the tracked skills. Fails when git lists none.
#
function load_skills()
{
	skill_names="$(skills)" || return $?
	[[ -n "$skill_names" ]] || return 1
}

#
# Tests whether a name is in skill_names.
#
function tracked()
{
	local name="$1"

	[[ $'\n'"$skill_names"$'\n' == *$'\n'"$name"$'\n'* ]]
}

#
# Prints the folders that hold a SKILL.md git does not track, one per line.
#
function untracked()
{
	local dir

	for dir in "$repo"/*/; do
		dir="${dir%/}"
		[[ -f "$dir/SKILL.md" ]] || continue
		tracked "${dir##*/}" || echo "${dir##*/}"
	done
	return 0
}

#
# Prints the state of <target>/<name>: ok, missing, untracked, stale, foreign
# or dir. Needs load_skills first.
#
function status()
{
	local target="$1"
	local name="$2"
	local link="$target/$name"

	if [[ -L "$link" ]]; then
		case "$(readlink "$link")" in
			"$repo/$name")
				if   tracked "$name"; then echo ok
				else echo stale
				fi
				;;
			"$repo"/*)	echo stale ;;
			*)		echo foreign ;;
		esac
	elif [[ -e "$link" ]]; then echo dir
	elif tracked "$name"; then echo missing
	elif [[ -f "$repo/$name/SKILL.md" ]]; then echo untracked
	else echo missing
	fi
}

#
# Prints tracked and untracked skills plus any target entries that link into
# the repo.
#
function names()
{
	local target link

	echo "$skill_names"
	untracked
	for target in "${targets[@]}"; do
		for link in "$target"/*; do
			[[ -L "$link" ]] || continue
			case "$(readlink "$link")" in
				"$repo"/*)	echo "${link##*/}" ;;
			esac
		done
	done
}
