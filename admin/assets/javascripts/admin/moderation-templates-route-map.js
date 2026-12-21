export default {
  resource: "admin.adminPlugins",
  path: "/plugins",
  map() {
    this.route("moderationTemplates", { path: "/moderation-templates" });
  },
};
