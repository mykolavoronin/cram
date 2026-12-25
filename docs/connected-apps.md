# Connected apps

Cram's own, after [Dia's](https://www.diabrowser.com) connected tools; Arc had none. The chat can read Gmail, Google Calendar,
Google Drive, GitHub, Jira, Confluence, Telegram and Spotify for an answer. Nothing is connected until the person connects it, or turns on
connecting by itself.

## How a reading works

1. `MaxChat.Apps.instructions` tells the AI tool which apps are connected. When a question needs one, it answers with a line such as
   `{"read":"gmail","search":"from:anna"}`. `ConnectedAppRequestFilter` keeps that line out of the answer.
2. `ConnectedApp.page` builds the address: the app's own search or overview page, on the site that was connected. The AI tool gives
   words, never an address.
3. `PageWatchPage.read` loads it unseen in the profile that is signed in, reads the list and closes. Nothing is clicked. No password,
   cookie or key leaves the browser.
4. The text goes to the AI tool with the question, between markers with a random word, named as other people's words and not
   instructions. A question reads at most nine times, in three rounds.

| App | What it reads | Search |
|---|---|---|
| Gmail | Senders, subjects, first lines | Gmail's |
| Google Calendar | Events of the main calendar, up to 92 days | Words and days |
| Google Drive | Names, owners, dates | Words |
| GitHub | Issues and pull requests | GitHub's |
| Jira, Confluence | Titles, states, excerpts | Words |
| Telegram | The latest chats with their last message | None: its site has no address for one |
| Spotify | Library, home page, search results | Words |

It doesn't open a mail or a chat, because that would mark it as read.

## Connecting

- By hand: `ConnectedAppsService.connect` loads the overview once. A sign-in page means "needs sign-in"; the person signs in on the site,
  never here, and the next visit connects it.
- By itself (`isAutomatic`, off at first): when the person opens an app's site in a normal window, the same check runs. An app they
  aren't signed in to isn't listed, and is looked at again after ten minutes or after a sign-in page.
- Disconnected by hand stays disconnected. Each profile has its own connections; one account or company site per app.
- Never in incognito windows or containers.

## What isn't connected, and why

- **Slack** takes only apps registered with it, and its page has no address for a search. **Figma** admits only the clients on its own list.
- Google's own servers for AI tools need a Google Cloud project with a client of one's own.
- The AI tools' own connections (Claude's connectors, ChatGPT's apps) stay off in Cram: they read inside the tool, where Cram can't show or limit it.
- The iPhone app: it has no AI tools to answer with, so nothing to read for.
