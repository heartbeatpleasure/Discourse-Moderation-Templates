import RouteTemplate from "ember-route-template";
import TemplateEditor from "../../components/template-editor";

export default RouteTemplate(
  <template><TemplateEditor @catalog={{@model}} /></template>
);
