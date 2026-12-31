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

If the pages need a server to run, build nothing and offer a copy: see "A static copy" below.

Upload the built version of a project that has a build step, never its source. If the built version is missing or older than the source, tell the owner that you are building it first, and run only the build script the project itself declares.

Stop and tell the owner, without fixing anything, when the build needs packages that are not installed, or fails. Show the project's own error.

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

## A static copy

For pages that need a server, such as an app with a database or a sign-in. The copy is new files that look like those pages, with made-up data, in a folder outside the project.

### Ask first

Tell the owner that these pages need a server. Name the pages you would copy, in the order a visitor sees them, so that the owner can strike some out. Then say: "I can make a static copy of these pages with made-up data and upload that. Your project is not changed."

When a build makes the project's styles, look for its finished stylesheets first: see "Styles that a build makes" below. If there are none, add: "Your project has no finished build, so I would write its styles by hand and the copy may look a little different. For a closer copy, build the project first and tell me when it is done."

Stop there and wait for a yes. What the owner typed to start this command is not a yes. If they build the project and say so, that is a yes: look for its stylesheets again. If they say no, say: "This project needs a server to run. DeathCloud takes static files only. Nothing was uploaded."

### Write the copy

This command makes a new folder outside the project and prints its path:

```bash
mktemp -d
```

Write the copy into a folder inside it that has the project's name. The cloud's label comes from that name.

- Read the code and the styles of the pages the owner agreed to, and write down what those pages show. Use the project's own fonts and pictures, and its own CSS unless a build makes it.
- Write one HTML file for each page. The first one is `index.html`.
- Link the pages with plain links to the next and the previous file, such as `<a href="step-2.html">Continue</a>`. Use no `<form>`, and give no input a `name`, so that nothing a reviewer types is sent.
- Use as little script as the look needs, and none that calls a server. Load nothing from another site.
- Make up all data yourself: invented names, addresses that end in `example.com`, round amounts. Take none from the project's seeds, fixtures, tests, logs or screenshots.
- Leave out loading, empty and error states unless the owner asked for them.

### Styles that a build makes

With Tailwind or Sass, for example, the project's CSS files do not work in a browser as they are.

- Use the finished stylesheets of the last production build, such as the `.css` files in `.next/static`, `dist` or `build`. From a build's folder copy only the stylesheets that the pages use, and the fonts and pictures they name. Change the addresses in them to the copies beside them.
- Drop the comment in a stylesheet that names a source map.
- Never use a stylesheet that a development server made. It is in a folder such as `.next/dev`, or it has comments that name the project's files or folders of this machine.
- Look up every class of the copy in those stylesheets. Write what is missing by hand, as plain CSS in a file of its own, from the project's theme.
- If there is no finished stylesheet, write all of it by hand in the same way.
- Do not run the build, Tailwind or any other tool for this.

### What you never do for it

To write the copy, never:

- start the app, or build it
- sign in anywhere
- open a database, or a dump or an export of one
- open a file that holds secrets, such as `.env`, a key or a token
- call the app's API

Put none of these into the copy: the project's source, source maps, settings, keys, tokens, cookies, real names, email addresses, amounts or account numbers, addresses of internal services, and saved pages or screenshots of a signed-in account.

### Upload it

Run the script as in step 2, with the copy's folder as FOLDER. Give the owner its lines as in step 3. When the cloud is live, add outside the block:

- "This is a copy with made-up data, not your running app."
- the path of the copy's folder
- where the styles come from, if a build makes them: the last build, with its date, or written by hand
- if you used a build's stylesheet: that it is the whole project's, so class names of other pages are in it
- what you left out, and anything you were not sure looks the same

## Sign out

```bash
"${CLAUDE_SKILL_DIR}/scripts/deathcloud.sh" sign-out
```

Give the owner its line in the same way.
