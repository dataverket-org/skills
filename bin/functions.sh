# shellcheck shell=bash
#
# Shared by every script in bin/. Sourced, never run.
#
# The repo is authoritative: a symlink into it whose skill is gone or not
# tracked by git is stale.
# Agents read ~/.claude/skills (Claude Code) and ~/.agents/skills (others).
# Claude Code alone reads the output style, from ~/.claude/output-styles.
# Claude Code 2.1.326 lists a style file that is a symlink.
#

repo="$(cd "${BASH_SOURCE[0]%/*}/.." && pwd)" || return $?
config_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
targets=("$config_dir/skills" "$HOME/.agents/skills")
style="$repo/output-styles/dataverket.md"
style_dir="$config_dir/output-styles"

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

#
# Prints the state of the output style in style_dir: ok, missing, foreign or
# file.
#
function style_status()
{
	local link="$style_dir/${style##*/}"

	if [[ -L "$link" ]]; then
		if   [[ "$(readlink "$link")" == "$style" ]]; then echo ok
		else echo foreign
		fi
	elif [[ -e "$link" ]]; then echo file
	else echo missing
	fi
}

#
# Links the output style into style_dir. A real file and a link to another
# place are left alone, as is every other file in style_dir.
#
function link_style()
{
	local link="$style_dir/${style##*/}"
	local old="$style_dir/planboard.md"
	local note

	if [[ ! -f "$style" ]]; then
		error "No output style at $style"
		return 1
	fi

	mkdir -p "$style_dir" || return $?
	case "$(style_status)" in
		ok)	;;
		missing)
			log "link   $link"
			ln -s "$style" "$link" || return $?
			;;
		*)	warn "skip   $link (not our symlink)" ;;
	esac

	# planboard.md was placed by hand before the style had a repository.
	if [[ -f "$old" && ! -L "$old" ]]; then
		note="note   $old is the old hand-placed style and can be"
		note+=" removed; a checkout whose own settings select"
		note+=" Planboard keeps it until that key is removed"
		log "$note"
	fi
	return 0
}

#
# Tests that every named tool is in PATH, and names the ones that are not.
#
function needs()
{
	local tool
	local missing=()

	for tool in "$@"; do
		command -v "$tool" >/dev/null || missing+=("$tool")
	done
	[[ ${#missing[@]} -eq 0 ]] && return

	error "Not in PATH: ${missing[*]}. Install and run again."
	return 1
}
