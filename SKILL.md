---
name: deathcloud
description: Turn a prototype into a link that dies in 24 hours.
argument-hint: "[what to upload]"
disable-model-invocation: true
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" *)
---

# DeathCloud

The owner wants a link to a prototype. They said what to upload: $ARGUMENTS

Work out which folder or page that is, then run the script. The script checks the files, uploads them, and prints the link. The first time, the owner has to approve this machine in between.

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

Copy every line the script prints into your own message, unchanged, inside a code block. The command's output alone may not be visible to the owner. Do not sum the lines up, reorder them or leave one out. Write anything of your own outside the block.

Then act on what the lines say. The script also ends with 0 while it waits for an approval, so 0 alone does not mean that anything was uploaded.

| The lines                                                                | What to do                                                                                                      |
| ------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------- |
| One starts with "Your DeathCloud is live"                                | Done.                                                                                                           |
| The last one starts with "Waiting for you to approve" or "Still waiting" | Nothing is uploaded yet. The owner has to approve this machine. See "Approval" below.                           |
| Anything else, and it ended with 1                                       | It stopped, and the last lines say why. Do not try again, change files or work around it unless the owner asks. |

### Approval

The script prints a code, and the approval page shows one too. The owner approves only if both are the same, so they need the code before the page opens.

1. Before you run anything else, send the owner the script's lines in a code block, as above. Both the address and the code must be in it: on a machine without a browser, the address is the only way to approve.
2. Run the same command again with `--wait`: `push --wait FOLDER`. It opens the page and waits for up to two minutes.
3. If it is still waiting, give the owner its lines and repeat step 2. Anything else is in the table.

Never add `--wait` to the first run. Never open the page yourself, and never say that the codes match: only the owner can see both.

## Sign out

```bash
"${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" sign-out
```

Give the owner its line in the same way.
