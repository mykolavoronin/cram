# Autopilot, schedules and saved prompts

Cram's own, after [Dia's](https://www.diabrowser.com) Autopilot, schedules and Skills; Arc had none of them. Off until it is
turned on in Settings ▸ Max, where a sheet first says what it does as you and what can go wrong (`AutopilotConsentSheet`), and Max ▸ "Runs on" has to name an AI command-line tool (Claude Code, Codex, Gemini CLI). Turn On All
leaves it alone.

- **Autopilot…** in the command bar, or **Task** under Add, opens a page to write the task on, beside the page in front
  (`repeat://new-task`, `AutopilotStartView`). It works in that page, or in a tab of its own.
- **Its chat** takes that page's place: the task, what it does now with the steps behind a click, Stop, and at the end the answer
  under "Worked for" (`ChatSession.work`, `ChatSteps`). A question to allow something takes the field's place (`AutopilotAskCard`) and
  gives it back with what was typed; one to be answered in words is answered in the field. A saved prompt opens the same chat. The
  dialog comes only when a run has no chat in a tab, and Autopilot Tasks still has every run.
- **New Repeating Task…**, or **Repeat** under Add, opens one for a task and its time in a sentence ("Every Friday at 9, …";
  `repeat://new`). The AI tool reads the time out of it (`AutopilotRequest`), a card shows what Cram understood, and only its
  Start Repeating keeps the task. A task starts on the page beside it only when the sentence is about that page.
- **The Morning Brief** on that page is ready-made: every day at 8:00, what is new on your first five Favorites (`MorningBrief`).
- Tasks are done once, daily or weekly. Schedules run while Cram is open and the Mac awake.
  One due less than three hours ago still runs when Cram opens or the Mac wakes; an older one is listed as missed, with Run Now.
- A repeating task has a **pinned tab** (`repeat://<id>`, `RepeatBrowser`) with its latest result, the earlier ones, Run Now, Edit,
  Pause and Stop Repeating. The line under its name says when it runs, what it does now, or the news, with a dot until it is opened.
  Removing the tab pauses the task, so none goes on unseen. Tabs sync between Macs and tasks don't: the other Mac's tab says so.
- **In the sidebar** a tab a task works in has three dots at its row's end. When it asks something they draw together into one dot,
  and the question stands under the tab's name in italics (`TaskMarkView`).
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
