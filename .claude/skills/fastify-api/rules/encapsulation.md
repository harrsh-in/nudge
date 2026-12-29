---
title: Plugins and Encapsulation
---

# Plugins and encapsulation

Each `register()` makes a child scope. Decorators, hooks and error handlers added inside stay inside, unless the plugin is wrapped with `fastify-plugin`.

## Rules

- Routes for one area are a plain plugin. Database, auth and other services are its options. Do not read globals.
- `fastify-plugin` is not installed. Add it only when sibling and parent code must see a decorator or a hook, and never wrap a route plugin with it: it leaks hooks to other routes.
- Call a guard such as `requireUser` inside the route plugin. Routes outside stay open.
- Plugin with a `done` callback: call `done()` once. Async plugin: no `done`.
- Use `prefix` on `register` for route groups. Do not repeat the prefix in each route.
- No autoload here. Register each plugin by hand in `buildApp`.
