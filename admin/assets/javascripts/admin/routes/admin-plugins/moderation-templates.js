import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class AdminPluginsModerationTemplatesRoute extends DiscourseRoute {
  model() {
    return ajax("/moderation-templates/catalog.json");
  }
  titleToken() {
    return "Moderation Templates";
  }
}
