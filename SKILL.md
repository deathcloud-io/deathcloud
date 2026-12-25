---
name: deathcloud
description: Turn a prototype into a link that dies in 24 hours.
argument-hint: "[what to upload]"
disable-model-invocation: true
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" *)
---

# DeathCloud

The owner wants a link to a prototype. They said what to upload: $ARGUMENTS

Work out which folder or page that is, then run the script once. The script checks the files, asks the owner to approve this machine the first time, uploads, and prints the link.

## 1. Choose what to upload

- "this", or nothing: the prototype this conversation has been working on. If there is none, the project in the current folder.
- "the dist folder": the folder with that name in this project.
- "the pricing page": the page those words describe. Find its file.
- "sign out": skip to "Sign out" below.

If more than one thing fits, ask the owner which one and name the choices. Do not guess.

DeathCloud takes static files. Look for them in this order:

1. The folder or file the owner named.
2. The built version, in the place this project's own settings say, or in `dist`, `build`, `out` or `_site`.
3. A folder with an `index.html` that needs no build.

Upload the built version of a project that has a build step, never its source. If the built version is missing or older than the source, tell the owner that you are building it first, and run only the build script the project itself declares.

Stop and tell the owner, without fixing anything, when:

- the build needs packages that are not installed, or fails. Show the project's own error.
- the project needs a server to run. Say: "This project needs a server to run. DeathCloud takes static files only. Nothing was uploaded."

Never install anything, and never change the owner's source, settings or prototype.

## 2. Run the script

```bash
"${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" push FOLDER
```

- Run it as a command of its own, with a timeout of 10 minutes.
- To open the link on a page other than `index.html`, add `--entry` and the page's path inside the folder: `push --entry pricing.html FOLDER`. For an address inside a single-page app, give the address: `--entry settings/team`.
- For one HTML file that uses no other local files, give the file in place of the folder.

## 3. Tell the owner

Give the owner every line the script prints, word for word. Then act on how it ended:

| Exit code | What to do |
| --- | --- |
| 0 | Done. |
| 10 | It is still waiting for approval. Run the same command again, until it ends with another code. |
| 1 | It stopped, and the last lines say why. Do not try again, change files or work around it unless the owner asks. |

## Sign out

```bash
"${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" sign-out
```
