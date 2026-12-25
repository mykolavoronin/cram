const presentation = {
    folderTitle: "Pull Requests",
    menuTitle: "Pull Requests",
    icon: "icon.svg",
    filters: [
        {id: "authored", title: "Created by Me", enabledByDefault: true},
        {id: "review", title: "Review Requests", enabledByDefault: true}
    ],
    groups: {title: "Repositories", description: "This list is generated based on your currently active pull requests."},
    statusMessages: {
        notSignedIn: "Not signed in to Bitbucket",
        rateLimited: "Bitbucket rate limit exceeded",
        unexpectedPage: "Failed to update: unexpected Bitbucket response",
        network: "Failed to update: Bitbucket can’t be reached"
    }
};

// Bitbucket's documented REST API 2.0, at the address its own pages use: there it takes the browser's session.
const api = "https://bitbucket.org/!api/2.0";
// Bitbucket has no list of review requests, only each repository's pull requests. A new one comes with a push,
// so the repositories pushed to last have it; the ones already in the folder are always asked.
const reviewRepositories = 20;
const knownRepositories = 40;
const pullFields = ["id", "title", "state", "draft", "comment_count", "created_on", "updated_on",
    "author.uuid", "author.display_name", "author.nickname", "destination.repository.full_name", "source.commit.hash",
    "participants.role", "participants.state", "participants.approved", "participants.user.uuid"];

function fail(code) { throw new Error(code); }
function text(value) { return typeof value === "string" && value.trim() !== ""; }
function query(values) { return Object.entries(values).map(([key, value]) => key + "=" + encodeURIComponent(value)).join("&"); }
function fields(names) { return ["next", ...names.map(name => "values." + name)].join(","); }
function path(name) { return name.split("/").map(encodeURIComponent).join("/"); }

// `optional`, for one workspace or repository: null when it refuses you, no values when it's gone. All else that isn't JSON fails.
function read(url, optional) {
    const response = cra.session.fetch(url, {headers: {Accept: "application/json"}});
    if (response.status === 0) fail("network");
    if (response.status === 401) fail("notSignedIn");
    if (response.status === 429) fail("rateLimited");
    if (optional && response.status === 403) return null;
    if (optional && response.status === 404) return {values: []};
    if (response.status < 200 || response.status >= 300) fail("unexpectedPage");
    if (!response.url.startsWith(api + "/")) fail("notSignedIn");
    try { return JSON.parse(response.body); } catch (_) { fail("unexpectedPage"); }
}

function list(url, optional) {
    const values = [];
    for (let page = 0; url; page++) {
        if (page === 20 || !url.startsWith(api + "/")) fail("unexpectedPage");
        const response = read(url, optional && page === 0);
        if (response === null) return null;
        if (!Array.isArray(response?.values)) fail("unexpectedPage");
        values.push(...response.values);
        url = response.next;
    }
    return values;
}

function date(value) {
    const time = Date.parse(value);
    return Number.isFinite(time) ? time / 1000 : null;
}

function participants(pull) { return Array.isArray(pull.participants) ? pull.participants : []; }

// Arc's review requests leave once you've reviewed.
function awaitsReview(pull, me) {
    return pull.author?.uuid !== me &&
        participants(pull).some(person => person?.user?.uuid === me && person.role === "REVIEWER" && !person.state && !person.approved);
}

function review(pull, me) {
    if (awaitsReview(pull, me)) return "awaitingYou";
    if (participants(pull).some(person => person?.state === "changes_requested")) return "changesRequested";
    return participants(pull).some(person => person?.state === "approved" || person?.approved === true) ? "approved" : null;
}

function item(pull, me) {
    const repository = pull?.destination?.repository?.full_name;
    if (!Number.isInteger(pull?.id) || pull.id <= 0 || !text(pull.title) || pull.state !== "OPEN" ||
        !text(repository) || repository.split("/").length !== 2) fail("unexpectedPage");
    const url = "https://bitbucket.org/" + path(repository) + "/pull-requests/" + pull.id;
    const details = {}, state = review(pull, me);
    if (typeof pull.draft === "boolean") details.draft = pull.draft;
    if (state) details.review = state;
    if (Number.isInteger(pull.comment_count) && pull.comment_count >= 0) details.commentCount = pull.comment_count;
    return {
        id: url,
        url,
        title: pull.title,
        subtitle: pull.author?.display_name || pull.author?.nickname || null,
        group: repository,
        createdAt: date(pull.created_on),
        updatedAt: date(pull.updated_on),
        ...(text(pull.source?.commit?.hash) ? {revision: pull.source.commit.hash} : {}),
        details
    };
}

function refresh(input) {
    const wanted = presentation.filters.filter(filter => input.filters.includes(filter.id)).map(filter => filter.id);
    if (!wanted.length) return {items: [], actions: [], preservedGroups: []};
    const me = read(api + "/user?fields=uuid")?.uuid;
    if (!text(me)) fail("unexpectedPage");
    const workspaces = list(api + "/user/workspaces?" + query({pagelen: 100, fields: fields(["workspace.slug"])}))
        .map(access => access?.workspace?.slug);
    if (!workspaces.every(text)) fail("unexpectedPage");
    const known = input.groups ?? [];
    const items = new Map(), closed = new Set();
    // A workspace or repository that refuses you for now (single sign-on, an allowed network) keeps its rows.
    const refuse = name => known.filter(group => group === name || group.startsWith(name + "/")).forEach(group => closed.add(group));
    const add = pulls => pulls.forEach(pull => { const value = item(pull, me); items.set(value.id, value); });

    if (wanted.includes("authored")) for (const workspace of workspaces) {
        const pulls = list(api + "/workspaces/" + path(workspace) + "/pullrequests/" + encodeURIComponent(me) + "?" +
            query({state: "OPEN", pagelen: 50, fields: fields(pullFields)}), true);
        if (pulls) add(pulls); else refuse(workspace);
    }
    if (wanted.includes("review")) {
        const recent = [];
        for (const workspace of workspaces) {
            // One page: the newest are first, and only those are asked.
            const page = read(api + "/repositories/" + path(workspace) + "?" + query({role: "member", sort: "-updated_on",
                pagelen: reviewRepositories, fields: "values.full_name,values.updated_on"}), true);
            if (page === null) { refuse(workspace); continue; }
            if (!Array.isArray(page?.values) || !page.values.every(repository => text(repository?.full_name))) fail("unexpectedPage");
            recent.push(...page.values);
        }
        recent.sort((a, b) => (date(b.updated_on) ?? 0) - (date(a.updated_on) ?? 0));
        const repositories = new Set([...recent.slice(0, reviewRepositories).map(repository => repository.full_name),
            ...known.filter(group => !closed.has(group) && workspaces.includes(group.split("/")[0])).slice(0, knownRepositories)]);
        for (const repository of repositories) {
            const pulls = list(api + "/repositories/" + path(repository) + "/pullrequests?" + query({
                q: 'state="OPEN" AND reviewers.uuid="' + me + '"', pagelen: 50, fields: fields(pullFields)}), true);
            if (pulls) add(pulls.filter(pull => awaitsReview(pull, me))); else refuse(repository);
        }
    }
    return {
        items: [...items.values()].sort((a, b) => (b.createdAt ?? -Infinity) - (a.createdAt ?? -Infinity) ||
            (a.url < b.url ? -1 : a.url > b.url ? 1 : 0)),
        actions: [],
        preservedGroups: [...closed]
    };
}

// Bitbucket keeps one build status per key; a check that ran again replaces it.
function checks(input) {
    const pull = /^https:\/\/bitbucket\.org\/([\w.%-]+\/[\w.%-]+)\/pull-requests\/(\d+)$/.exec(input.url ?? "");
    if (!pull) return {};
    try {
        const statuses = list(api + "/repositories/" + pull[1] + "/pullrequests/" + pull[2] + "/statuses?" +
            query({pagelen: 100, fields: fields(["key", "name", "state", "updated_on"])}));
        const states = {SUCCESSFUL: "passed", FAILED: "failed", STOPPED: "failed", INPROGRESS: "pending"};
        const latest = new Map();
        for (const status of statuses) {
            if (!text(status?.key) || !Object.prototype.hasOwnProperty.call(states, status.state)) return {};
            const previous = latest.get(status.key);
            if (!previous || (date(status.updated_on) ?? 0) > (date(previous.updated_on) ?? 0)) latest.set(status.key, status);
        }
        if (!latest.size) return {};
        const result = {passed: 0, failed: 0, pending: 0, skipped: 0, failing: []};
        for (const status of latest.values()) {
            const state = states[status.state];
            result[state]++;
            if (state === "failed" && result.failing.length < 3) result.failing.push(text(status.name) ? status.name : status.key);
        }
        return {checks: result};
    } catch (_) { return {}; }
}

return {
    describe() { return presentation; }, refresh, checks,
    signIn() {
        return {title: "Sign In to Bitbucket…", url: "https://bitbucket.org/account/signin/", warning: "Sign back in to Bitbucket.",
            emptyText: "Pull requests from you and your team will show up here automatically",
            failureText: "We’re having trouble connecting to Bitbucket; click here to see your Pull Requests.",
            failureURL: "https://bitbucket.org/dashboard/overview", instanceLabel: "Bitbucket"};
    },
    // Creating a pull request refreshes the folder, as on GitHub.
    pageChanged(input) {
        const pull = /^https:\/\/bitbucket\.org\/([^\/?#]+\/[^\/?#]+)\/pull-requests\/\d+/.exec(input.url)?.[1];
        const created = pull && (input.previousURL ?? "").startsWith("https://bitbucket.org/" + pull + "/pull-requests/new");
        return {state: input.state ?? {}, refreshAfter: created ? [5, 45] : [], checkSignIn: input.url.startsWith("https://bitbucket.org/")};
    }
};
