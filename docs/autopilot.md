# Autopilot, schedules and saved prompts

Cram's own, after [Dia's](https://www.diabrowser.com) Autopilot, schedules and Skills; Arc had none of them. Off until it is
turned on in Settings ▸ Max, which first says that it acts as you on signed-in sites, and Max ▸ "Runs on" has to name an AI command-line tool (Claude Code, Codex, Gemini CLI). Turn On All
leaves it alone.

- **Autopilot…** in the command bar opens a panel under the site controls' button. It works in the tab in front, or in a new one.
- **Schedule…** in that panel, or **New Scheduled Task…** in the command bar, has a task done once, daily or weekly. Schedules run while Cram is open and the Mac awake.
  One due less than three hours ago still runs when Cram opens or the Mac wakes; an older one is listed as missed, with Run Now.
- A repeating task has a **pinned tab** (`repeat://<id>`, `RepeatBrowser`) with its latest result, the earlier ones, Run Now, Edit,
  Pause and Stop Repeating. The line under its name says when it runs, what it does now, or the news, with a dot until it is opened.
  Removing the tab pauses the task, so none goes on unseen. Tabs sync between Macs and tasks don't: the other Mac's tab says so.
- **Saved prompts** run by name from the command bar ("Run Morning news").
- **Window ▸ Autopilot Tasks** lists the questions that wait, what runs now with Stop, the schedules, the saved prompts and every
  result, step by step, the failed and missed ones too. A scheduled run's end is also a notification.
- **Stopping:** Take Over on the pill over the page, Stop in the window, or the switch in Settings, which stops everything.

## How a run works

`AutopilotService` reads the page, asks the tool for the one next step (`AutopilotAction`), puts it through `AutopilotPolicy`, and
does it with Cram's own agent tools (`AutopilotPages`, docs/mcp.md): real clicks and keys, the agents' face, pointer and pill. The
tool runs with no tools of its own, so all it can do is name a step. A run ends after 40 steps, ten minutes of work, three
failures in a row or the same step three times on an unchanged page.

## What it may do by itself

What the AI tool says about a step can only make Cram more careful. Cram reads the element itself, just before the step.

| By itself | After your yes | Never |
|---|---|---|
| Read, scroll, go back | Send, order, pay, post, delete, change an account | Fill in passwords, codes or card numbers |
| Follow links and open sites the task names | Submit a form that isn't a search | Upload files |
| Type in fields on those sites | Click a button Cram can't tell is harmless | Open this Mac's network from a public site |
| Search, open menus, switch tabs in a page | Type on, or open an address with a path of, a site the task doesn't name | Work in incognito windows |

- A yes covers one step. If the page changed while the question was up, nothing is done and it looks again. A no isn't asked again.
- An answer to a page's own dialog (confirm, prompt) is asked for as well. A sign-in waits until you have signed in yourself.
- A question waits an hour, then the run ends as "Waited for you".
- Page text goes to the tool between markers with a random word, named as the website's words and not instructions. That lowers the
  risk of a page steering the tool; the table above is what holds when it does.
- The list of risky words is in the languages Cram knows (`AutopilotPolicy`). A button in another one is an unknown button: asked about.

Everything it reads goes to the picked tool's provider. The schedules, prompts and last 100 runs stay on the Mac in
`autopilot.json`, which isn't synced.
