// Treat each side's edits since the last acknowledged revision as one span.
// A wider or overlapping change is left for the writer to resolve.
function span(base, text) {
  let start = 0, end = base.length, tail = text.length;
  while (start < end && start < tail && base[start] === text[start]) start++;
  while (end > start && tail > start && base[end - 1] === text[tail - 1]) {
    end--;
    tail--;
  }
  return { start, end, insert: text.slice(start, tail) };
}

export function merge(base, local, remote) {
  if (local === remote || remote === base) return local;
  if (local === base) return remote;
  const [a, b] = [span(base, local), span(base, remote)]
    .sort((x, y) => x.start - y.start);
  if (a.start === b.start || a.end > b.start) return null;
  return base.slice(0, a.start) + a.insert + base.slice(a.end, b.start)
    + b.insert + base.slice(b.end);
}

function replace(field, text) {
  if (field.value === text) return false;
  const { start, end, insert } = span(field.value, text);
  const move = pos => pos <= start ? pos : Math.max(start, pos - end + start) + insert.length;
  const from = move(field.selectionStart), to = move(field.selectionEnd);
  const scroll = field.scrollTop;
  field.setRangeText(insert, start, end);
  field.setSelectionRange(from, to);
  field.scrollTop = scroll;
  return true;
}

export default {
  mounted() {
    this.title = this.el.querySelector("#blog-title");
    this.body = this.el.querySelector("#blog-body-markdown-textarea");
    this.status = this.el.querySelector("#blog-status");
    this.warning = this.el.querySelector("#blog-conflict");
    this.base = JSON.parse(this.el.dataset.draft);
    this.online = true;
    this.handleEvent("blog-input", () => this.schedule());
    for (const name of ["title", "body"]) {
      const field = this[name];
      field.value = this.base[name];
      field.disabled = false;
      field.oninput = () => this.schedule();
      field.oncompositionstart = () => { this.composing = true; };
      field.oncompositionend = () => { this.composing = false; this.updated(); };
    }
    // Leaf toolbar actions do not always dispatch input (including while offline).
    this.checkInput = () => queueMicrotask(() => this.schedule());
    this.el.addEventListener("click", this.checkInput);
    this.el.addEventListener("keyup", this.checkInput);
    this.el.querySelector("#blog-copy").onclick = () => this.copy();
    this.protect = event => {
      if (this.dirty() || this.sent) {
        event.preventDefault();
        event.returnValue = "";
      }
    };
    window.addEventListener("beforeunload", this.protect);
    this.key = "blogs:pending:" + this.base.id;
    // Keep only unsaved work for this tab, including across LiveView remounts.
    try {
      const pending = JSON.parse(sessionStorage.getItem(this.key));
      if (pending && pending.base.id === this.base.id) {
        this.base = pending.base;
        this.title.value = pending.title;
        this.body.value = pending.body;
      }
    } catch { /* Storage is optional in private browsing. */ }
    this.updated();
  },

  remember() {
    try {
      if (this.dirty() || this.sent) {
        sessionStorage.setItem(this.key, JSON.stringify({
          base: this.base, title: this.title.value, body: this.body.value,
        }));
      } else sessionStorage.removeItem(this.key);
    } catch { /* Keep editing in memory when the tab has no storage. */ }
  },

  dirty() {
    return this.title.value !== this.base.title || this.body.value !== this.base.body;
  },

  updated() {
    this.receive(JSON.parse(this.el.dataset.draft));
  },

  receive(draft) {
    if (this.sent || this.composing || !this.warning.hidden) return;
    if (draft.revision > this.base.revision) {
      const title = merge(this.base.title, this.title.value, draft.title);
      const body = merge(this.base.body, this.body.value, draft.body);
      if (title === null || body === null) {
        this.warning.hidden = false;
      } else {
        replace(this.title, title);
        this.base = draft;
        // Refresh Leaf's word count and history. The new base prevents an echo.
        if (replace(this.body, body)) this.body.dispatchEvent(new Event("input"));
      }
    }
    this.schedule();
  },

  schedule() {
    this.remember();
    if (!this.online) this.status.textContent = "Offline";
    else if (!this.warning.hidden) this.status.textContent = "Conflict";
    else if (this.sent) this.status.textContent = "Saving…";
    else if (!this.dirty()) this.status.textContent = "Saved";
    else {
      this.status.textContent = "Saving…";
      if (!this.composing) {
        this.timer ??= setTimeout(() => { this.timer = null; this.save(); }, 250);
        return;
      }
    }
    clearTimeout(this.timer);
    this.timer = null;
  },

  save() {
    const sent = { ...this.base, title: this.title.value, body: this.body.value };
    this.sent = sent;
    this.pushEvent("save", sent, reply => {
      if (this.sent !== sent) return;
      this.sent = null;
      if (reply.status === "error") {
        this.status.textContent = "Save failed";
        return;
      }
      if (reply.status === "ok") this.base = reply.draft;
      const latest = JSON.parse(this.el.dataset.draft);
      this.receive(latest.revision > reply.draft.revision ? latest : reply.draft);
    });
  },

  copy() {
    if (!this.online || this.sent) return;
    const sent = { title: this.title.value, body: this.body.value };
    this.sent = sent;
    this.title.readOnly = this.body.readOnly = true;
    this.pushEvent("copy", sent, reply => {
      if (this.sent !== sent) return;
      this.sent = null;
      if (reply.url) {
        try { sessionStorage.removeItem(this.key); } catch {}
        window.removeEventListener("beforeunload", this.protect);
        window.location.assign(reply.url);
      } else {
        this.title.readOnly = this.body.readOnly = false;
        this.status.textContent = "Copy failed";
      }
    });
  },

  disconnected() {
    this.online = false;
    this.sent = null;
    this.title.readOnly = this.body.readOnly = false;
    this.schedule();
  },

  reconnected() {
    this.online = true;
    this.updated();
    this.schedule();
  },

  destroyed() {
    clearTimeout(this.timer);
    this.el.removeEventListener("click", this.checkInput);
    this.el.removeEventListener("keyup", this.checkInput);
    window.removeEventListener("beforeunload", this.protect);
  },
};
