#!/usr/bin/env bash

. "${0%/*}/../helper.sh"

function test_link_links_a_signed_clean_main_into_both_folders()
{
	run_script link

	assertEquals "$output" 0 "$code"
	assertLinked "$claude/alpha" alpha
	assertLinked "$claude/beta"  beta
	assertLinked "$agents/alpha" alpha
	assertLinked "$agents/beta"  beta
}

function test_link_changes_nothing_on_a_second_run()
{
	run_script link

	run_script link

	assertEquals "exit status" 0 "$code"
	assertEquals "no message" "" "$output"
}

function test_link_skips_an_untracked_skill()
{
	mkdir "$work/gamma"
	echo "name: gamma" > "$work/gamma/SKILL.md"

	run_script link

	assertEquals "$output" 0 "$code"
	assertLinked "$claude/alpha" alpha
	assertAbsent "$claude/gamma"
	assertAbsent "$agents/gamma"
}

function test_link_removes_a_link_to_an_untracked_skill()
{
	mkdir -p "$work/gamma" "$claude"
	echo "name: gamma" > "$work/gamma/SKILL.md"
	ln -s "$work/gamma" "$claude/gamma"

	run_script link

	assertEquals "$output" 0 "$code"
	assertAbsent "$claude/gamma"
}

function test_link_removes_a_link_to_a_skill_that_is_gone()
{
	mkdir -p "$agents"
	ln -s "$work/gone" "$agents/gone"

	run_script link

	assertEquals "$output" 0 "$code"
	assertAbsent "$agents/gone"
}

function test_link_replaces_a_link_to_another_folder_of_the_repo()
{
	mkdir -p "$claude"
	ln -s "$work/beta" "$claude/alpha"

	run_script link

	assertEquals "$output" 0 "$code"
	assertLinked "$claude/alpha" alpha
}

function test_link_leaves_a_real_folder_alone()
{
	mkdir -p "$claude/alpha"
	echo "mine" > "$claude/alpha/SKILL.md"

	run_script link

	assertEquals "$output" 0 "$code"
	assertEquals "mine" "$(< "$claude/alpha/SKILL.md")"
	assertContains "$output" "skip   $claude/alpha"
	assertLinked "$agents/alpha" alpha
}

function test_link_leaves_a_link_to_somewhere_else_alone()
{
	mkdir -p "$claude" "$scratch/elsewhere/alpha" "$scratch/elsewhere/other"
	ln -s "$scratch/elsewhere/alpha" "$claude/alpha"
	ln -s "$scratch/elsewhere/other" "$claude/other"

	run_script link

	assertEquals "$output" 0 "$code"
	assertEquals "$scratch/elsewhere/alpha" "$(readlink "$claude/alpha")"
	assertEquals "$scratch/elsewhere/other" "$(readlink "$claude/other")"
}

function test_link_links_nothing_on_a_branch()
{
	work_git switch -q -c topic

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "nothing was linked"
	assertAbsent "$claude"
	assertAbsent "$agents"
}

function test_link_links_nothing_with_a_changed_tracked_file()
{
	echo "edit" >> "$work/beta/references/more.md"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertAbsent "$claude"
}

function test_link_links_nothing_with_an_untracked_file_inside_a_skill()
{
	echo "new" > "$work/alpha/new.md"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertAbsent "$claude"
}

function test_link_links_nothing_at_an_unsigned_head()
{
	commit_unsigned

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is not signed"
	assertAbsent "$claude"
}

function test_link_links_nothing_at_a_head_signed_by_an_unlisted_key()
{
	commit_unlisted

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "$(fingerprint unlisted)"
	assertAbsent "$claude"
}

function test_link_links_nothing_without_a_signers_file()
{
	git config --global --unset gpg.ssh.allowedSignersFile

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "No allowed signers file is configured"
	assertAbsent "$claude"
}

function test_link_links_nothing_with_a_signers_file_of_the_checkouts_own()
{
	work_git config --local gpg.ssh.allowedSignersFile "$signers"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.ssh.allowedsignersfile"
	assertAbsent "$claude"
}

function test_link_refuses_a_git_older_than_2_34()
{
	fake_git --version "echo 'git version 2.33.8'; exit 0"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Needs git 2.34 or newer, but found 2.33.8"
	assertAbsent "$claude"
}

function test_link_removes_no_link_when_git_cannot_list_the_skills()
{
	run_script link
	fake_git ':(glob)*/SKILL.md' "exit 128"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertLinked "$claude/alpha" alpha
	assertLinked "$agents/beta"  beta
}

function test_link_removes_no_link_when_git_tracks_no_skill()
{
	run_script link
	work_git rm -q -r alpha beta
	commit_signed "no skills"

	run_script link

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "git tracks no skill"
	[[ -L "$claude/alpha" && -L "$agents/beta" ]]
	assertTrue "the links are still there" $?
}

function test_link_works_from_another_directory()
{
	output="$(cd / && "$work/bin/link" 2>&1)"
	code=$?

	assertEquals "$output" 0 "$code"
	assertLinked "$claude/alpha" alpha
}

SHUNIT_PARENT=$0 . $SHUNIT2
