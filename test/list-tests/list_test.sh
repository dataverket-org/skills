#!/usr/bin/env bash

. "${0%/*}/../helper.sh"

#
# Prints the MAIN column of a skill's row in the last output.
#
function main_column()
{
	local name="$1"
	local words

	while read -r -a words; do
		[[ "${words[0]}" == "$name" ]] && echo "${words[3]}"
	done <<< "$output"
}

function test_list_says_same_for_a_linked_signed_clean_main()
{
	run_script link

	run_script list

	assertEquals "exit status" 0 "$code"
	assertContains "$output" "SKILL          .claude  .agents  MAIN"
	assertContains "$output" "alpha          ok       ok       same       First"
	assertContains "$output" "beta           ok       ok       same       Second"
	assertNotContains "$output" "changed"
}

function test_list_says_missing_before_the_first_link()
{
	run_script list

	assertContains "$output" "alpha          missing  missing  same"
}

function test_list_says_changed_for_a_skill_with_a_changed_file()
{
	echo "edit" >> "$work/alpha/SKILL.md"

	run_script list

	assertEquals "exit status" 0 "$code"
	assertEquals "alpha" changed "$(main_column alpha)"
	assertEquals "beta" same "$(main_column beta)"
	assertContains "$output" "changed:    a tracked file differs"
}

function test_list_says_untracked_for_a_skill_with_an_untracked_file()
{
	echo "new" > "$work/beta/new.md"

	run_script list

	assertEquals "alpha" same "$(main_column alpha)"
	assertEquals "beta" untracked "$(main_column beta)"
	assertContains "$output" "untracked:  a file git does not track, or ignores"
}

function test_list_says_untracked_for_a_skill_with_an_ignored_file()
{
	mkdir "$work/beta/.tmp"
	echo "new" > "$work/beta/.tmp/state"

	run_script list

	assertEquals "beta" untracked "$(main_column beta)"
}

function test_list_says_untracked_for_an_untracked_skill()
{
	mkdir "$work/gamma"
	printf 'description: Third\n' > "$work/gamma/SKILL.md"

	run_script list

	assertEquals "alpha" same "$(main_column alpha)"
	assertEquals "gamma" untracked "$(main_column gamma)"
}

function test_list_says_branch_on_another_branch()
{
	work_git switch -q -c topic

	run_script list

	assertEquals "exit status" 0 "$code"
	assertEquals "alpha" branch "$(main_column alpha)"
	assertEquals "beta" branch "$(main_column beta)"
	assertContains "$output" "branch:     the checkout is not on main"
}

function test_list_says_unverified_at_an_unsigned_head_and_why()
{
	commit_unsigned

	run_script list

	assertEquals "exit status" 0 "$code"
	assertEquals "alpha" unverified "$(main_column alpha)"
	assertContains "$output" "unverified: the checkout did not pass the guard's check"
	assertContains "$output" "is not signed"
}

function test_list_says_changed_before_branch()
{
	work_git switch -q -c topic
	echo "edit" >> "$work/alpha/SKILL.md"

	run_script list

	assertEquals "alpha" changed "$(main_column alpha)"
	assertEquals "beta" branch "$(main_column beta)"
}

function test_list_shows_a_stale_link_without_a_state()
{
	mkdir -p "$claude"
	ln -s "$work/gone" "$claude/gone"

	run_script list

	assertContains "$output" "gone           stale    missing  -"
}

function test_list_says_changed_for_a_linked_skill_whose_SKILL_md_is_deleted()
{
	run_script link
	rm "$work/alpha/SKILL.md"

	run_script list

	assertEquals "exit status" 0 "$code"
	assertContains "$output" "alpha          stale    stale    changed"
	assertContains "$output" "changed:    a tracked file differs"
}

function test_list_shows_an_unlinked_skill_whose_SKILL_md_is_deleted()
{
	rm "$work/alpha/SKILL.md"

	run_script list

	assertContains "$output" "alpha          missing  missing  changed"
}

function test_list_says_changed_for_a_file_flagged_assume_unchanged()
{
	work_git update-index --assume-unchanged beta/SKILL.md
	echo "edit" >> "$work/beta/SKILL.md"

	run_script list

	assertEquals "alpha" same "$(main_column alpha)"
	assertEquals "beta" changed "$(main_column beta)"
}

function test_list_says_same_when_a_tag_is_named_main()
{
	work_git tag -m "tag" main

	run_script list

	assertEquals "alpha" same "$(main_column alpha)"
}

function test_list_does_not_run_a_monitor_of_the_checkouts_configuration()
{
	printf '#!/bin/sh\ntouch "%s"\n' "$scratch/ran" > "$scratch/monitor"
	chmod +x "$scratch/monitor"
	work_git config --local core.fsmonitor "$scratch/monitor"

	run_script list

	assertEquals "exit status" 0 "$code"
	assertEquals "alpha" unverified "$(main_column alpha)"
	assertContains "$output" "  core.fsmonitor, local"
	assertAbsent "$scratch/ran"
}

function test_list_leaves_the_index_file_as_it_is()
{
	local before

	before="$(cksum < "$work/.git/index")"
	touch -t 203001010000 "$work/alpha/SKILL.md"

	run_script list

	assertEquals "alpha" same "$(main_column alpha)"
	assertEquals "the index" "$before" "$(cksum < "$work/.git/index")"
}

SHUNIT_PARENT=$0 . $SHUNIT2
