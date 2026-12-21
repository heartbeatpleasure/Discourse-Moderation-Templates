import Component from "@glimmer/component";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import { i18n } from "discourse-i18n";

// Core disables its generic Settings button for plugins with only an enable flag.
export default class ModerationTemplatesSettings extends Component {
  @service currentUser;

  static shouldRender({ plugin }) {
    return plugin?.enabledSetting === "moderation_templates_enabled";
  }

  get showEditor() {
    const plugin = this.args.outletArgs.plugin;
    return this.currentUser?.admin && plugin?.enabled &&
      plugin.enabledSetting === "moderation_templates_enabled";
  }

  <template>
    {{#if this.showEditor}}
      <LinkTo
        class="btn btn-default btn-text btn-small"
        data-plugin-setting-button={{@outletArgs.plugin.name}}
        @route="adminPlugins.moderationTemplates"
      >
        {{i18n "admin.plugins.change_settings_short"}}
      </LinkTo>
    {{else}}
      {{yield}}
    {{/if}}
  </template>
}
