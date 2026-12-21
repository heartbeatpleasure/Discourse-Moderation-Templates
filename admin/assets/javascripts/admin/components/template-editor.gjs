import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { scheduleOnce } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";
import { extractError } from "discourse/lib/ajax-error";

const limits = { hours: 87600, days: 3650, months: 120, years: 10, forever: 0 };
const blank = {
  name: "", active: false, suspend: true, silence: false, editable: true,
  reason: "", message: "", note: "", amount: 0, unit: "days",
};

export default class TemplateEditor extends Component {
  nextId = 0;
  revision = this.args.catalog.revision;
  @tracked items = this.args.catalog.items.map(data => this.wrap(data));
  @tracked expanded = null;
  @tracked query = "";
  @tracked filter = "all";
  @tracked busy = false;
  @tracked status = "";
  @tracked error = "";
  @tracked dirty = false;

  wrap(data) {
    return { id: "dmt-entry-" + ++this.nextId, data };
  }

  get full() {
    return this.items.length >= 100;
  }

  get visible() {
    const q = this.query.trim().toLowerCase();
    return this.items.map(({ id, data }, i) => {
      const match = this.filter === "all" ||
        (this.filter === "inactive" ? !data.active : data[this.filter]);
      const text = [data.name, data.reason, data.message, data.note].join(" ");
      const duration = data.unit === "forever" ? "Forever" : data.amount > 0 ?
        data.amount + " " + (Number(data.amount) === 1 ? data.unit.slice(0, -1) : data.unit) :
        "Default duration";
      return {
        id, data, duration, number: i + 1, index: i,
        open: this.expanded === id, first: i === 0, last: i === this.items.length - 1,
        matches: match && text.toLowerCase().includes(q),
      };
    }).filter(row => row.open || row.matches);
  }

  markDirty() {
    this.dirty = true;
    this.status = "Unsaved changes";
    this.error = "";
  }

  @action change(index, key, event) {
    const el = event.target;
    const value = el.type === "checkbox" ? el.checked : el.value;
    this.items = this.items.map((row, i) => i === index ?
      { ...row, data: { ...row.data, [key]: value } } : row);
    this.markDirty();
  }

  @action search(event) {
    this.query = event.target.value;
    this.expanded = null;
  }

  @action setFilter(event) {
    this.filter = event.target.value;
    this.expanded = null;
  }

  @action resetFilters() {
    this.query = "";
    this.filter = "all";
  }

  @action toggle(id) {
    this.expanded = this.expanded === id ? null : id;
    if (this.expanded) {
      this.reveal();
    }
  }

  reveal(focus = false) {
    const id = this.expanded;
    scheduleOnce("afterRender", this, () => {
      const body = document.getElementById(id);
      if (!body) { return; }
      body.parentElement.scrollIntoView({ block: "start" });
      if (focus) { body.querySelector("input")?.focus({ preventScroll: true }); }
    });
  }

  @action add() {
    if (this.busy || this.full) { return; }
    this.resetFilters();
    const row = this.wrap({ ...blank });
    this.items = [...this.items, row];
    this.expanded = row.id;
    this.markDirty();
    this.reveal(true);
  }

  @action move(i, delta) {
    const copy = this.items.slice();
    const j = i + delta;
    if (j < 0 || j >= copy.length) { return; }
    [copy[i], copy[j]] = [copy[j], copy[i]];
    this.items = copy;
    this.markDirty();
    this.reveal();
  }

  @action remove(i) {
    if (!window.confirm("Remove this template on the next save? Existing sanctions remain unchanged.")) { return; }
    this.items = this.items.filter((_, n) => n !== i);
    this.expanded = null;
    this.markDirty();
  }

  invalid(i, message) {
    this.resetFilters();
    this.expanded = this.items[i].id;
    this.error = "Template " + (i + 1) + " · " + message;
    this.reveal();
  }

  @action async save(event) {
    event.preventDefault();
    if (this.busy || !this.dirty) { return; }
    const names = new Set();
    const items = [];
    for (const [i, { data }] of this.items.entries()) {
      const name = data.name.trim();
      const reason = data.reason.trim();
      const amount = data.unit === "forever" ? 0 : Number(data.amount);
      if (!name || !reason) { return this.invalid(i, "Enter a name and a reason."); }
      if (names.has(name.toLowerCase())) { return this.invalid(i, "Choose a unique name."); }
      names.add(name.toLowerCase());
      if (!data.suspend && !data.silence) { return this.invalid(i, "Select Suspend or Silence."); }
      if ((data.unit !== "forever" && data.amount === "") || !Number.isInteger(amount) || amount < 0 || amount > limits[data.unit]) {
        return this.invalid(i, "Enter a whole duration between 0 and " + limits[data.unit] + ".");
      }
      items.push({ ...data, name, reason, amount });
    }
    this.busy = true;
    this.error = "";
    this.status = "Saving…";
    try {
      const data = await ajax("/moderation-templates/catalog.json", {
        type: "PUT", data: { moderation_templates_catalog: JSON.stringify({ revision: this.revision, items }) }
      });
      if (data?.revision !== this.revision + 1 || !Array.isArray(data.items) ||
          data.items.length !== items.length) {
        this.status = "Save unconfirmed";
        this.error = "Reload the editor to verify the saved version.";
        return;
      }
      this.revision = data.revision;
      this.items = data.items.map((row, i) => ({ id: this.items[i].id, data: row }));
      this.dirty = false;
      this.status = "Saved. Reopen active moderation dialogs to refresh.";
    } catch (error) {
      this.status = "Unsaved changes";
      this.error = extractError(error) || "Save failed";
    } finally { this.busy = false; }
  }

  <template>
    <style>
      .dmt-catalog {
        --dmt-border: var(--primary-low);
        --dmt-muted: var(--primary-high);
        width: 100%;
        max-width: 72rem;
        min-width: 0;
        color: var(--primary);
        container-type: inline-size;
      }
      .dmt-catalog *,
      .dmt-catalog *::before {
        box-sizing: border-box;
      }
      .dmt-catalog .dmt-top,
      .dmt-catalog .dmt-tools,
      .dmt-catalog .dmt-line,
      .dmt-catalog .dmt-save,
      .dmt-catalog .dmt-duration {
        display: flex;
        flex-wrap: wrap;
        align-items: center;
        gap: 0.75rem;
      }
      .dmt-catalog .dmt-top {
        justify-content: space-between;
      }
      .dmt-catalog .dmt-top h2 {
        margin: 0;
      }
      .dmt-catalog .dmt-tip {
        color: var(--dmt-muted);
        margin: 0.55rem 0 1.25rem;
      }
      .dmt-catalog .dmt-tools {
        margin-bottom: 1.1rem;
      }
      .dmt-catalog .dmt-tools > span,
      .dmt-catalog small,
      .dmt-catalog .dmt-time {
        color: var(--dmt-muted);
        font-size: 0.9em;
        font-weight: 400;
      }
      .dmt-catalog .dmt-tools > input {
        flex: 1 1 14rem;
      }
      .dmt-catalog .dmt-tools > select {
        width: auto;
        min-width: 9rem;
      }
      .dmt-catalog .dmt-card {
        border: 1px solid var(--dmt-border);
        border-radius: 0.6rem;
        margin-bottom: 0.65rem;
        background: var(--secondary);
        scroll-margin-top: calc(var(--header-offset, 4rem) + 1.5rem);
      }
      .dmt-catalog .dmt-card:has(.dmt-body) {
        border-color: var(--tertiary-medium, var(--tertiary));
      }
      .dmt-catalog .dmt-summary {
        width: 100%;
        display: grid;
        grid-template-columns: 1rem minmax(0, 1fr) auto 10rem 6rem;
        gap: 0.85rem;
        align-items: center;
        text-align: left;
        cursor: pointer;
        font: inherit;
        padding: 0.95rem 1.2rem;
        background: transparent;
        color: inherit;
        border: 0;
        border-radius: 0.6rem;
      }
      .dmt-catalog .dmt-summary:hover,
      .dmt-catalog .dmt-summary[aria-expanded="true"] {
        background: var(--primary-very-low);
      }
      .dmt-catalog .dmt-summary:focus-visible {
        outline: 2px solid var(--tertiary);
        outline-offset: 1px;
      }
      .dmt-catalog .dmt-chevron {
        width: 0.48rem;
        height: 0.48rem;
        border: solid currentColor;
        border-width: 0 2px 2px 0;
        transform: rotate(-45deg);
      }
      .dmt-summary[aria-expanded="true"] .dmt-chevron {
        transform: rotate(45deg);
      }
      .dmt-catalog .dmt-summary strong {
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
      }
      .dmt-catalog .dmt-summary[aria-expanded="true"] strong {
        white-space: normal;
        overflow-wrap: anywhere;
      }
      .dmt-catalog .dmt-tags {
        display: flex;
        gap: 0.35rem;
        flex-wrap: wrap;
      }
      .dmt-catalog .dmt-tags span,
      .dmt-catalog .dmt-state {
        padding: 0.18rem 0.6rem;
        border-radius: 1rem;
        font-size: 0.82em;
        line-height: 1.45;
        background: var(--primary-low);
        color: var(--primary);
      }
      .dmt-catalog .dmt-time {
        text-align: right;
      }
      .dmt-catalog .dmt-state {
        justify-self: end;
        font-weight: 600;
      }
      .dmt-catalog .dmt-state.is-active {
        background: var(--success-low, #def5e6);
        color: var(--success-high, #155531);
      }
      .dmt-catalog fieldset.dmt-body {
        margin: 0;
        padding: clamp(1rem, 3cqw, 2rem);
        min-width: 0;
        border: 0;
        display: grid;
        grid-template-columns: minmax(0, 1fr);
        gap: 1.4rem;
      }
      .dmt-catalog .dmt-field {
        display: grid;
        grid-template-columns: minmax(0, 1fr);
        gap: 0.45rem;
        margin: 0;
        font-weight: 600;
      }
      .dmt-catalog .dmt-field > span {
        display: flex;
        align-items: baseline;
        gap: 0.6rem;
        justify-content: space-between;
        flex-wrap: wrap;
      }
      .dmt-catalog .dmt-body input:not([type="checkbox"]),
      .dmt-catalog .dmt-body textarea,
      .dmt-catalog .dmt-body select,
      .dmt-catalog .dmt-tools input,
      .dmt-catalog .dmt-tools select {
        display: block;
        margin: 0;
        min-width: 0;
        max-width: 100%;
        padding: 0.65rem 0.8rem;
        font: inherit;
        font-weight: 400;
        line-height: 1.45;
        min-height: 2.8rem;
        height: auto;
        border: 1px solid var(--primary-medium);
        border-radius: 0.4rem;
        background-color: var(--secondary);
        color: var(--primary);
      }
      .dmt-catalog .dmt-body .dmt-field input[type="text"],
      .dmt-catalog .dmt-body .dmt-field textarea {
        width: 100%;
        max-width: none;
      }
      .dmt-catalog .dmt-body .dmt-field textarea {
        resize: vertical;
        min-height: 8rem;
      }
      .dmt-catalog .dmt-body .dmt-field textarea[rows="7"] {
        min-height: 12rem;
      }
      .dmt-catalog .dmt-options {
        display: grid;
        grid-template-columns: 1fr 1fr;
        gap: 1.1rem;
        padding: 1rem;
        background: var(--primary-very-low);
        border-radius: 0.45rem;
      }
      .dmt-catalog .dmt-line,
      .dmt-catalog .dmt-duration {
        margin-top: 0.55rem;
      }
      .dmt-catalog .dmt-line label {
        display: inline-flex;
        align-items: center;
        gap: 0.45rem;
        margin: 0;
        font-weight: 400;
        cursor: pointer;
      }
      .dmt-catalog .dmt-line input[type="checkbox"] {
        margin: 0;
        flex-shrink: 0;
        width: 1.1rem;
        height: 1.1rem;
        accent-color: var(--tertiary);
      }
      .dmt-catalog .dmt-duration input[type="number"] {
        width: 6rem;
      }
      .dmt-catalog .dmt-duration select {
        width: auto;
        flex: 0 1 12rem;
      }
      .dmt-catalog .dmt-order {
        border-top: 1px solid var(--dmt-border);
        padding-top: 1rem;
        margin: 0;
      }
      .dmt-catalog .dmt-order button:last-child,
      .dmt-catalog .dmt-save button {
        margin-left: auto;
      }
      .dmt-catalog .dmt-empty {
        padding: 2rem;
        text-align: center;
        border: 1px dashed var(--dmt-border);
      }
      .dmt-catalog .dmt-save {
        position: sticky;
        bottom: 0;
        background: var(--secondary);
        padding: 1rem 0;
        border-top: 1px solid var(--dmt-border);
        z-index: 2;
        margin-top: 1rem;
      }
      .dmt-catalog [role="alert"] {
        color: var(--danger);
        overflow-wrap: anywhere;
      }
      @container (max-width: 44rem) {
        .dmt-catalog .dmt-summary {
          grid-template-columns: 0.75rem minmax(0, 1fr) auto;
          gap: 0.5rem;
          padding: 0.8rem;
        }
        .dmt-catalog .dmt-tags {
          grid-row: 2;
          grid-column: 2;
        }
        .dmt-catalog .dmt-state {
          grid-row: 1;
          grid-column: 3;
        }
        .dmt-catalog .dmt-time {
          grid-row: 2;
          grid-column: 3;
        }
        .dmt-catalog .dmt-options {
          grid-template-columns: 1fr;
        }
        .dmt-catalog .dmt-duration select {
          flex: 1 1 8rem;
        }
        .dmt-catalog .dmt-tools > input {
          flex-basis: 100%;
        }
        .dmt-catalog .dmt-tools > select {
          flex-grow: 1;
        }
      }

    </style>
    <form class="dmt-catalog" novalidate {{on "submit" this.save}}>
      <div class="dmt-top">
        <h2>Moderation Templates</h2>
        <button type="button" class="btn btn-primary" disabled={{or this.busy this.full}} {{on "click" this.add}}>+ Add template</button>
      </div>
      <p class="dmt-tip">Select a template to edit it. Staff see active templates in the order shown here.</p>
      <div class="dmt-tools">
        <input type="search" aria-label="Search templates" placeholder="Search templates and messages" value={{this.query}} {{on "input" this.search}} />
        <select aria-label="Filter templates" {{on "change" this.setFilter}}>
          <option value="all" selected={{eq this.filter "all"}}>All templates</option>
          <option value="active" selected={{eq this.filter "active"}}>Active</option>
          <option value="inactive" selected={{eq this.filter "inactive"}}>Inactive</option>
          <option value="suspend" selected={{eq this.filter "suspend"}}>Suspend</option>
          <option value="silence" selected={{eq this.filter "silence"}}>Silence</option>
        </select>
        <span>{{this.visible.length}} of {{this.items.length}}</span>
      </div>
      {{#each this.visible key="id" as |row|}}
        <section class="dmt-card">
          <button type="button" class="dmt-summary" aria-expanded={{if row.open "true" "false"}} aria-controls={{row.id}} {{on "click" (fn this.toggle row.id)}}>
            <span class="dmt-chevron" aria-hidden="true"></span>
            <strong>{{if row.data.name row.data.name "Untitled template"}}</strong>
            <span class="dmt-tags">
              {{#if row.data.suspend}}<span>Suspend</span>{{/if}}
              {{#if row.data.silence}}<span>Silence</span>{{/if}}
            </span>
            <span class="dmt-time">{{row.duration}}</span>
            <span class="dmt-state {{if row.data.active 'is-active'}}">{{if row.data.active "Active" "Inactive"}}</span>
          </button>
          {{#if row.open}}
            <fieldset id={{row.id}} class="dmt-body" disabled={{this.busy}}>
              <label class="dmt-field">Template name
                <input type="text" maxlength="80" value={{row.data.name}} {{on "input" (fn this.change row.index "name")}} />
              </label>
              <div class="dmt-options">
                <div>
                  <strong>Available for</strong>
                  <div class="dmt-line">
                    <label><input type="checkbox" checked={{row.data.suspend}} {{on "change" (fn this.change row.index "suspend")}} />Suspend</label>
                    <label><input type="checkbox" checked={{row.data.silence}} {{on "change" (fn this.change row.index "silence")}} />Silence</label>
                  </div>
                </div>
                <div>
                  <strong>Template options</strong>
                  <div class="dmt-line">
                    <label><input type="checkbox" checked={{row.data.active}} {{on "change" (fn this.change row.index "active")}} />Active</label>
                    <label><input type="checkbox" checked={{row.data.editable}} {{on "change" (fn this.change row.index "editable")}} />Allow staff edits</label>
                  </div>
                  <small>When off, staff must keep the applied reason, message and any preset duration to submit. They can restore the original fields to use Custom.</small>
                </div>
              </div>
              <div>
                <strong>Duration</strong>
                <div class="dmt-duration">
                  {{#unless (eq row.data.unit "forever")}}
                    <input aria-label="Duration" type="number" min="0" step="1" value={{row.data.amount}} {{on "input" (fn this.change row.index "amount")}} />
                  {{/unless}}
                  <select aria-label="Duration unit" {{on "change" (fn this.change row.index "unit")}}>
                    <option selected={{eq row.data.unit "hours"}} value="hours">Hours</option>
                    <option selected={{eq row.data.unit "days"}} value="days">Days</option>
                    <option selected={{eq row.data.unit "months"}} value="months">Months</option>
                    <option selected={{eq row.data.unit "years"}} value="years">Years</option>
                    <option selected={{eq row.data.unit "forever"}} value="forever">Forever</option>
                  </select>
                  {{#if (eq row.data.unit "forever")}}
                    <small>Uses the Discourse Forever option.</small>
                  {{else}}
                    <small>Use 0 to keep the original duration.</small>
                  {{/if}}
                </div>
              </div>
              <label class="dmt-field">
                <span>Reason <small>May be public</small></span>
                <input type="text" maxlength="300" value={{row.data.reason}} {{on "input" (fn this.change row.index "reason")}} />
              </label>
              <label class="dmt-field">
                <span>Message to user <small>{{row.data.message.length}} / 4000</small></span>
                <textarea rows="7" maxlength="4000" value={{row.data.message}} {{on "input" (fn this.change row.index "message")}} />
              </label>
              <label class="dmt-field">
                <span>Moderator instructions <small>Staff only</small></span>
                <textarea rows="4" maxlength="1000" value={{row.data.note}} {{on "input" (fn this.change row.index "note")}} />
              </label>
              <div class="dmt-line dmt-order">
                <button type="button" class="btn btn-small" disabled={{row.first}} {{on "click" (fn this.move row.index -1)}}>Move up</button>
                <button type="button" class="btn btn-small" disabled={{row.last}} {{on "click" (fn this.move row.index 1)}}>Move down</button>
                <button type="button" class="btn btn-small btn-danger" {{on "click" (fn this.remove row.index)}}>Remove</button>
                <button type="button" class="btn btn-small" {{on "click" (fn this.toggle row.id)}}>Collapse</button>
              </div>
            </fieldset>
          {{/if}}
        </section>
      {{else}}
        <div class="dmt-empty">
          {{#if this.items.length}}
            No matching templates. <button class="btn btn-small" type="button" {{on "click" this.resetFilters}}>Clear filters</button>
          {{else}}
            Add your first template to get started.
          {{/if}}
        </div>
      {{/each}}
      <div class="dmt-save">
        <span role="status">{{this.status}}</span>
        {{#if this.error}}<span role="alert">{{this.error}}</span>{{/if}}
        <button type="submit" class="btn btn-primary" disabled={{or this.busy (not this.dirty)}}>Save changes</button>
      </div>
    </form>
  </template>
}
