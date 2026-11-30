#!/usr/bin/env bash

. "${0%/*}/../helper.sh"

origin="$scratch/origin.git"
upstream="$scratch/upstream"

#
# Runs git in the clone that pushes to origin.
#
function upstream_git()
{
	git -C "$upstream" "$@"
}

#
# Prints the head of the scratch repository.
#
function head()
{
	work_git rev-parse HEAD
}

function setUp()
{
	write_config || return $?
	make_repo    || return $?

	rm -rf "$origin" "$upstream" || return $?
	git clone -q --bare "$work" "$origin" || return $?
	work_git remote add origin "$origin" || return $?
	work_git fetch -q origin || return $?
	git clone -q "$origin" "$upstream" || return $?
}

function test_update_advances_to_a_verified_head_and_links()
{
	echo "edit" >> "$upstream/alpha/SKILL.md"
	upstream_git commit -q -a -m "edit"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertEquals "at the fetched head" \
		"$(upstream_git rev-parse HEAD)" "$(head)"
	assertEquals "on main" main "$(work_git symbolic-ref --short HEAD)"
	assertLinked "$claude/alpha" alpha
	assertLinked "$agents/beta"  beta
}

function test_update_links_when_there_is_nothing_new()
{
	local before

	before="$(head)"

	run_script update

	assertEquals "$output" 0 "$code"
	assertEquals "head" "$before" "$(head)"
	assertLinked "$claude/alpha" alpha
}

function test_update_refuses_an_unsigned_fetched_head()
{
	local before

	before="$(head)"
	echo "edit" >> "$upstream/alpha/SKILL.md"
	upstream_git commit -q -a --no-gpg-sign -m "agent"
	upstream_git push -q origin main

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is not signed"
	assertContains "$output" "main is not advanced!"
	assertEquals "head" "$before" "$(head)"
	assertEquals "clean" "" "$(work_git status --porcelain)"
	assertAbsent "$claude"
}

function test_update_passes_after_the_advice_for_an_unsigned_fetched_head()
{
	local unsigned

	upstream_git commit -q --allow-empty --no-gpg-sign -m "agent"
	upstream_git push -q origin main
	unsigned="$(upstream_git rev-parse --short=12 HEAD)"

	run_script update

	assertContains "$output" "It is the head of origin/main"
	assertContains "$output" "  git merge --no-ff -S $unsigned"
	assertContains "$output" "  git push origin main"
	assertNotContains "$output" "git reset"

	work_git merge -q --no-ff -S -m "merge" "$unsigned"
	work_git push -q origin main
	run_script update

	assertEquals "$output" 0 "$code"
	assertLinked "$claude/alpha" alpha
}

function test_update_advances_to_the_remote_head_when_a_tag_is_named_origin_main()
{
	work_git tag -m "tag" origin/main
	upstream_git commit -q --allow-empty -m "new"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertEquals "at the fetched head" \
		"$(upstream_git rev-parse HEAD)" "$(head)"
}

function test_update_refuses_a_fetched_head_signed_by_an_unlisted_key()
{
	local before

	before="$(head)"
	echo "edit" >> "$upstream/alpha/SKILL.md"
	upstream_git -c "user.signingkey=$HOME/unlisted" commit -q -a -m "forge"
	upstream_git push -q origin main

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "$(fingerprint unlisted)"
	assertEquals "head" "$before" "$(head)"
	assertAbsent "$claude"
}

function test_update_checks_the_signature_of_the_fetched_head_only()
{
	echo "edit" >> "$upstream/alpha/SKILL.md"
	upstream_git commit -q -a --no-gpg-sign -m "agent"
	upstream_git commit -q --allow-empty -m "signed on top"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertEquals "at the fetched head" \
		"$(upstream_git rev-parse HEAD)" "$(head)"
}

function test_update_refuses_a_branch_before_it_fetches()
{
	local before

	upstream_git commit -q --allow-empty -m "new"
	upstream_git push -q origin main
	before="$(work_git rev-parse origin/main)"
	work_git switch -q -c topic

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "nothing was fetched"
	assertEquals "origin/main" "$before" "$(work_git rev-parse origin/main)"
	assertAbsent "$claude"
}

function test_update_refuses_a_changed_tracked_file()
{
	local before

	before="$(head)"
	echo "edit" >> "$work/alpha/SKILL.md"

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Tracked files are changed"
	assertEquals "head" "$before" "$(head)"
	assertAbsent "$claude"
}

function test_update_refuses_a_diverged_main_with_what_git_said()
{
	local before

	commit_signed "local"
	before="$(head)"
	upstream_git commit -q --allow-empty -m "remote"
	upstream_git push -q origin main

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Not possible to fast-forward"
	assertContains "$output" "main does not fast-forward"
	assertEquals "head" "$before" "$(head)"
	assertAbsent "$claude"
}

function test_update_keeps_a_main_that_is_ahead_of_origin()
{
	local before

	commit_signed "local merge"
	before="$(head)"

	run_script update

	assertEquals "$output" 0 "$code"
	assertContains "$output" "main already holds origin/main"
	assertEquals "head" "$before" "$(head)"
	assertLinked "$claude/alpha" alpha
}

function test_update_refuses_when_the_fetch_fails()
{
	work_git remote set-url origin "$scratch/nowhere.git"

	run_script update

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Fetching origin failed"
	assertAbsent "$claude"
}

function test_update_says_when_the_settings_source_changed()
{
	mkdir "$upstream/settings"
	echo "{}" > "$upstream/settings/settings.json"
	upstream_git add -A
	upstream_git commit -q -m "settings"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertContains "$output" "The settings source changed"
	assertNotContains "$output" "The rules block changed"
}

function test_update_says_when_the_rules_block_changed()
{
	mkdir "$upstream/rules"
	echo "rule" > "$upstream/rules/safety.md"
	upstream_git add -A
	upstream_git commit -q -m "rules"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertContains "$output" "The rules block changed"
	assertNotContains "$output" "The settings source changed"
}

function test_update_says_nothing_of_sources_that_did_not_change()
{
	echo "edit" >> "$upstream/alpha/SKILL.md"
	upstream_git commit -q -a -m "edit"
	upstream_git push -q origin main

	run_script update

	assertEquals "$output" 0 "$code"
	assertNotContains "$output" "source changed"
	assertNotContains "$output" "block changed"
}

SHUNIT_PARENT=$0 . $SHUNIT2
