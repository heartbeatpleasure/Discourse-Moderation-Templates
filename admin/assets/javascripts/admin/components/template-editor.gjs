import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn, get } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import { extractError } from "discourse/lib/ajax-error";

export default class TemplateEditor extends Component {
  @tracked items = this.args.catalog.items.slice();
  @tracked busy = false;
  @tracked status = "";
  revision = this.args.catalog.revision;
  flags = ["active", "suspend", "silence", "editable"];

  @action change(index, key, event) {
    const el = event.target;
    const value = el.type === "checkbox" ? el.checked :
      key === "amount" ? el.valueAsNumber : el.value;
    this.items = this.items.map((row,i) => i === index ? {...row, [key]:value} : row);
    this.status = "Unsaved changes";
  }

  @action add() {
    this.items = [...this.items, {name:"", active:false, suspend:true, silence:false,
      editable:true, reason:"", message:"", note:"", amount:0, unit:"days"}];
    this.status = "Unsaved changes";
  }

  @action move(i, delta) {
    const copy = this.items.slice();
    const j = i + delta;
    if (j < 0 || j >= copy.length) {return;}
    [copy[i],copy[j]] = [copy[j],copy[i]];
    this.items = copy;
    this.status = "Unsaved changes";
  }

  @action remove(i) {
    if (window.confirm("Remove this template on the next save? Existing sanctions remain unchanged.")) {
      this.items = this.items.filter((_, n) => n !== i);
      this.status = "Unsaved changes";
    }
  }

  @action async save(event) {
    event.preventDefault();
    if (this.busy) {return;}
    this.busy = true;
    this.status = "Saving…";
    try {
      const data = await ajax("/moderation-templates/catalog.json", {
        type:"PUT", data:{catalog:JSON.stringify({revision:this.revision,items:this.items})}
      });
      this.revision = data.revision;
      this.items = data.items;
      this.status = "Saved. Reopen any active moderation dialogs to refresh.";
    } catch (error) {
      this.status = extractError(error) || "Save failed";
    } finally { this.busy = false; }
  }

  <template>
    <form class="dmt-editor" {{on "submit" this.save}}>
      <h2>Moderation Templates</h2>
      <p>Changes apply after saving. Order determines the staff menu. Keep personal details out of reusable text.</p>
      {{#each this.items key="@index" as |row i|}}
        <fieldset disabled={{this.busy}}>
          <legend>{{row.name}}</legend>
          <label>Name <input required maxlength="80" value={{row.name}} {{on "input" (fn this.change i "name")}} /></label>
          <div class="dmt-actions">
            {{#each this.flags as |flag|}}
              <label><input type="checkbox" checked={{get row flag}} {{on "change" (fn this.change i flag)}} /> {{flag}}</label>
            {{/each}}
          </div>
          <small>Clear editable to require the exact text while this template is applied. Staff can still use Custom separately.</small>
          <label>Reason · potentially public <input required maxlength="300" value={{row.reason}} {{on "input" (fn this.change i "reason")}} /></label>
          <label>Message to user <textarea rows="4" maxlength="4000" value={{row.message}} {{on "input" (fn this.change i "message")}} /></label>
          <label>Staff only · instructions <textarea rows="2" maxlength="1000" value={{row.note}} {{on "input" (fn this.change i "note")}} /></label>
          <div class="dmt-actions">
            <label>Duration (0 keeps original) <input type="number" min="0" step="1" required value={{row.amount}} {{on "input" (fn this.change i "amount")}} /></label>
            <select aria-label="Duration unit" {{on "change" (fn this.change i "unit")}}>
              <option selected={{eq row.unit "hours"}} value="hours">Hours</option>
              <option selected={{eq row.unit "days"}} value="days">Days</option>
              <option selected={{eq row.unit "months"}} value="months">Calendar months</option>
            </select>
            <button type="button" class="btn" {{on "click" (fn this.move i -1)}}>Move up</button>
            <button type="button" class="btn" {{on "click" (fn this.move i 1)}}>Move down</button>
            <button type="button" class="btn btn-danger" {{on "click" (fn this.remove i)}}>Remove</button>
          </div>
        </fieldset>
      {{/each}}
      <div class="dmt-actions dmt-save">
        <button type="button" class="btn" disabled={{this.busy}} {{on "click" this.add}}>Add template</button>
        <button type="submit" class="btn btn-primary" disabled={{this.busy}}>Save templates</button>
        <span role="status">{{this.status}}</span>
      </div>
    </form>
  </template>
}
