#!/usr/bin/env bash

. "${0%/*}/../helper.sh"

function test_guard_passes_on_a_signed_clean_main()
{
	run_guard

	assertEquals "no message" "" "$output"
	assertEquals "passes" 0 "$code"
}

function test_guard_refuses_a_branch()
{
	work_git switch -q -c topic

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is on topic, not on main"
	assertContains "$output" "switch main"
}

function test_guard_refuses_a_detached_head()
{
	work_git switch -q --detach

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is on a detached head, not on main"
}

function test_guard_refuses_a_changed_tracked_file()
{
	echo "edit" >> "$work/alpha/SKILL.md"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Tracked files are changed"
	assertContains "$output" "alpha/SKILL.md"
}

function test_guard_refuses_a_changed_tracked_file_outside_a_skill()
{
	echo "edit" >> "$work/bin/link"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "bin/link"
}

function test_guard_refuses_a_staged_change()
{
	echo "edit" >> "$work/alpha/SKILL.md"
	work_git add alpha/SKILL.md

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Tracked files are changed"
}

function test_guard_refuses_an_untracked_file_inside_a_skill()
{
	echo "new" > "$work/beta/references/new.md"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "hold untracked or ignored files"
	assertContains "$output" "?? beta/references/new.md"
}

function test_guard_refuses_an_ignored_file_inside_a_skill()
{
	mkdir "$work/alpha/.tmp"
	echo "new" > "$work/alpha/.tmp/state"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "hold untracked or ignored files"
	assertContains "$output" "!! alpha/.tmp/"
}

function test_guard_passes_with_an_untracked_skill()
{
	mkdir "$work/gamma"
	echo "name: gamma" > "$work/gamma/SKILL.md"

	run_guard

	assertEquals "no message" "" "$output"
	assertEquals "passes" 0 "$code"
}

function test_guard_passes_with_an_untracked_file_outside_the_skills()
{
	echo "note" > "$work/notes.txt"

	run_guard

	assertEquals "passes" 0 "$code"
}

function test_guard_refuses_an_unsigned_head()
{
	commit_unsigned

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is not signed"
	assertContains "$output" "fast-forward to an agent's commit"
	assertContains "$output" "git merge --no-ff -S"
	assertNotContains "$output" "allowedSignersFile"
}

function test_guard_passes_after_the_advice_for_an_unsigned_head()
{
	local signed unsigned

	signed="$(work_git rev-parse --short=12 HEAD)"
	commit_unsigned
	unsigned="$(work_git rev-parse --short=12 HEAD)"

	run_guard

	assertContains "$output" "Move main back to $signed, then merge"
	assertContains "$output" "  git reset --keep $signed"
	assertContains "$output" "  git merge --no-ff -S $unsigned"

	work_git reset -q --keep "$signed"
	work_git merge -q --no-ff -S -m "merge" "$unsigned"
	run_guard

	assertEquals "$output" 0 "$code"
}

function test_guard_names_no_commit_when_no_ancestor_is_signed()
{
	work_git commit -q --amend --no-gpg-sign -m "unsigned root"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Move main back to the last signed commit"
	assertContains "$output" "git reset --keep <the last signed commit>"
}

function test_guard_refuses_a_head_signed_by_an_unlisted_key()
{
	commit_unlisted

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "signed by a key that is not listed"
	assertContains "$output" "$(fingerprint unlisted)"
	assertContains "$output" "$signers"
	assertNotContains "$output" "is not signed"
}

function test_guard_refuses_when_no_signers_file_is_configured()
{
	git config --global --unset gpg.ssh.allowedSignersFile

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "No allowed signers file is configured"
	assertContains "$output" "  mkdir -p \"$XDG_CONFIG_HOME/git\""
	assertContains "$output" \
		"  echo '<email> <public key>' >> \"$XDG_CONFIG_HOME/git/allowed_signers\""
	assertContains "$output" \
		"  git config --global gpg.ssh.allowedSignersFile \"$XDG_CONFIG_HOME/git"
	assertContains "$output" "README.md"
	assertNotContains "$output" "is not signed"
}

function test_guard_refuses_when_the_signers_file_does_not_exist()
{
	rm "$signers"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "The allowed signers file $signers does not exist"
}

function test_guard_reads_a_signers_file_named_in_an_included_global_file()
{
	git config --global --unset gpg.ssh.allowedSignersFile
	git config --file "$HOME/more.config" gpg.ssh.allowedSignersFile "$signers"
	git config --global include.path "$HOME/more.config"

	run_guard

	assertEquals "passes" 0 "$code"
}

function test_guard_refuses_a_signers_file_in_the_checkouts_configuration()
{
	git config --global --unset gpg.ssh.allowedSignersFile
	work_git config --local gpg.ssh.allowedSignersFile "$signers"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Set outside git's global configuration"
	assertContains "$output" "  gpg.ssh.allowedsignersfile, local"
}

function test_guard_refuses_a_checkout_that_vouches_for_an_unlisted_key()
{
	echo "test@example.org $(< "$HOME/unlisted.pub")" > "$scratch/own"
	work_git config --local gpg.ssh.allowedSignersFile "$scratch/own"
	commit_unlisted

	run_guard

	assertEquals "git itself is satisfied" G "$(work_git log -1 --format='%G?')"
	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.ssh.allowedsignersfile"
}

function test_guard_refuses_a_signing_program_in_the_checkouts_configuration()
{
	work_git config --local gpg.ssh.program /usr/bin/true

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.ssh.program"
}

function test_guard_refuses_a_format_in_the_checkouts_configuration()
{
	work_git config --local gpg.format ssh

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.format"
}

function test_guard_refuses_a_file_included_by_the_checkouts_configuration()
{
	git config --file "$scratch/own.config" gpg.minTrustLevel undefined
	work_git config --local include.path "$scratch/own.config"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.mintrustlevel"
}

function test_guard_refuses_a_worktree_configuration()
{
	work_git config --local extensions.worktreeConfig true
	work_git config --worktree gpg.ssh.revocationFile "$scratch/revoked"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "gpg.ssh.revocationfile, worktree"
}

function test_guard_refuses_a_relative_signers_file()
{
	echo "test@example.org $(< "$HOME/listed.pub")" > "$work/signers"
	git config --global gpg.ssh.allowedSignersFile signers

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is inside the checkout"
}

function test_guard_refuses_a_signers_file_inside_the_checkout()
{
	echo "test@example.org $(< "$HOME/listed.pub")" > "$work/signers"
	git config --global gpg.ssh.allowedSignersFile "$work/signers"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "is inside the checkout"
}

function test_guard_refuses_a_changed_file_flagged_assume_unchanged()
{
	work_git update-index --assume-unchanged alpha/SKILL.md
	echo "edit" >> "$work/alpha/SKILL.md"

	run_guard

	assertEquals "git status sees nothing" "" "$(work_git status --porcelain)"
	assertEquals "refuses" 1 "$code"
	assertContains "$output" "leaves their"
	assertContains "$output" "alpha/SKILL.md"
	assertContains "$output" \
		"git update-index --no-assume-unchanged --no-skip-worktree <file>"

	work_git update-index --no-assume-unchanged --no-skip-worktree \
		alpha/SKILL.md
	run_guard

	assertContains "$output" "Tracked files are changed"
}

function test_guard_refuses_a_changed_file_flagged_skip_worktree()
{
	work_git update-index --skip-worktree beta/references/more.md
	echo "edit" >> "$work/beta/references/more.md"

	run_guard

	assertEquals "git status sees nothing" "" "$(work_git status --porcelain)"
	assertEquals "refuses" 1 "$code"
	assertContains "$output" "beta/references/more.md"
}

function test_guard_refuses_a_worktree_named_in_the_checkouts_configuration()
{
	cp -R "$work" "$scratch/copy"
	echo "edit" >> "$work/alpha/SKILL.md"
	work_git config --local core.worktree "$scratch/copy"

	run_guard
	rm -rf "$scratch/copy"

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "  core.worktree, local"
}

function test_guard_does_not_run_a_monitor_of_the_checkouts_configuration()
{
	printf '#!/bin/sh\ntouch "%s"\n' "$scratch/ran" > "$scratch/monitor"
	chmod +x "$scratch/monitor"
	work_git config --local core.fsmonitor "$scratch/monitor"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "  core.fsmonitor, local"
	assertAbsent "$scratch/ran"
}

function test_guard_refuses_a_signers_file_named_in_the_environment()
{
	export GIT_CONFIG_COUNT=1
	export GIT_CONFIG_KEY_0=gpg.ssh.allowedSignersFile
	export GIT_CONFIG_VALUE_0="$signers"

	run_guard

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "  gpg.ssh.allowedsignersfile, command"
	assertContains "$output" "GIT_CONFIG_"
}

function test_guard_refuses_when_git_cannot_say_where_a_key_is_set()
{
	fake_git --show-scope "exit 129"

	run_guard

	assertEquals "refuses" 129 "$code"
	assertContains "$output" "Could not read git's configuration"
}

function test_guard_passes_when_a_tag_is_named_main()
{
	work_git tag -m "tag" main

	run_guard

	assertEquals "heads/main" "$(work_git symbolic-ref --short HEAD)"
	assertEquals "$output" 0 "$code"
}

function test_guard_judges_its_own_repo_whatever_GIT_DIR_names()
{
	git init -q "$scratch/elsewhere"
	export GIT_DIR="$scratch/elsewhere/.git"

	run_guard
	rm -rf "$scratch/elsewhere"

	assertEquals "$output" 0 "$code"
}

function test_guard_says_when_only_the_system_names_a_signers_file()
{
	git config --global --unset gpg.ssh.allowedSignersFile
	unset GIT_CONFIG_NOSYSTEM
	export GIT_CONFIG_SYSTEM="$scratch/system.config"
	git config --file "$GIT_CONFIG_SYSTEM" gpg.ssh.allowedSignersFile "$signers"

	run_guard
	rm -f "$scratch/system.config"

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "named in git's system"
	assertContains "$output" "The guard reads the global one"
	assertNotContains "$output" "No allowed signers file is configured"
}

function test_guard_refuses_an_ssh_signature_without_ssh_keygen()
{
	mkdir -p "$scratch/fake"
	printf '#!/bin/sh\nexec "%s" "$@"\n' "$real_git" > "$scratch/fake/git"
	chmod +x "$scratch/fake/git"
	PATH="$scratch/fake"

	run_guard
	PATH="$real_path"

	assertEquals "refuses" 1 "$code"
	assertContains "$output" "Could not find ssh-keygen"
}

SHUNIT_PARENT=$0 . $SHUNIT2
