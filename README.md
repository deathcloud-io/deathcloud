# DeathCloud

DeathCloud turns a prototype into a link that dies in 24 hours, built to collect human feedback before it does.

**DeathCloud is not open yet.** The command works only for people who have been let in at https://deathcloud.io.

Works in: Claude Code

## Install

Paste this line into Claude Code, or run it in a terminal:

```bash
git clone https://github.com/deathcloud-io/deathcloud ~/.claude/skills/deathcloud
```

Then say what to upload:

- `/deathcloud this`
- `/deathcloud the pricing page`
- `/deathcloud the dist folder`

If the pages need a server to run, your agent offers to write a static copy of them with made-up data, in a folder outside your project. It starts only after you say yes. Claude Code may then ask for your permission to make that folder, to write into it and to run the upload.

The first time, your agent shows you a code. Then a page opens in your browser where you sign in and approve this machine. Approve only if the page shows the same code.

DeathCloud takes static files, up to 25 MB and 2,000 files at a time. It needs a Mac or Linux, with `curl` and `tar`.

## What is sent

- The files of the folder or page you name, or of the static copy you said yes to
- The name of the project's folder, as the cloud's label
- The page to open first, if you named one
- This machine's distance from UTC, so that times are right for you
- The version of this package

Your files are never changed. The page your reviewers open gets one script from DeathCloud, so that they can leave comments on it.

These stay on your machine and are left out: hidden files and folders, `node_modules`, links and shell scripts.

The script looks at the files' names before anything is sent, and stops when it finds one of these:

- **A file that may hold a secret,** by its name: a private key, a password file, or anything like `.env` or `prod.env`. It does not look inside files, so a password written into a page is not found.
- **A project's source.** That is a folder with code that a build or a server turns into pages, such as `.tsx`, `.vue`, `.php` or `.py`, or with the settings of such a project. Name the folder with the built pages instead. A folder of plain pages with a `package.json` beside them is fine.

## The key

After you approve, a key is kept in `~/.config/deathcloud/claude-code.key`, readable by you only. It can upload clouds as you and sign itself out, nothing else. It ends when you sign out, when you press Revoke on https://deathcloud.io/account, or after 90 days without use.

If you keep `~/.config` in a repository, leave `deathcloud` out of it.

## Update, sign out, remove

Update:

```bash
git -C ~/.claude/skills/deathcloud pull
```

Sign this machine out: `/deathcloud sign out`

Remove it, after signing out:

```bash
rm -rf ~/.claude/skills/deathcloud ~/.config/deathcloud
```

## The code

`SKILL.md` tells the agent what to do, and `scripts/deathcloud.sh` does it. Both are short enough to read before you trust them. `node --test` runs the tests, with no packages to install.

Questions: hello@deathcloud.io

MIT license, copyright to1 Labs LLC.
