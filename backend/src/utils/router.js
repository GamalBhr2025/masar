export class Router {
  constructor() {
    this.routes = [];
  }

  add(method, pattern, ...handlers) {
    const paramNames = [];
    const regexStr = pattern
      .replace(/\/+/g, '/')
      .replace(/\/$/, '')
      .replace(/:([a-zA-Z0-9_]+)/g, (_, name) => {
        paramNames.push(name);
        return '([^/]+)';
      });
    const regex = new RegExp(`^${regexStr || '/'}$`);
    this.routes.push({
      method: method.toUpperCase(),
      regex,
      paramNames,
      handlers,
    });
  }

  get(pattern, ...handlers) {
    this.add('GET', pattern, ...handlers);
  }

  post(pattern, ...handlers) {
    this.add('POST', pattern, ...handlers);
  }

  put(pattern, ...handlers) {
    this.add('PUT', pattern, ...handlers);
  }

  patch(pattern, ...handlers) {
    this.add('PATCH', pattern, ...handlers);
  }

  delete(pattern, ...handlers) {
    this.add('DELETE', pattern, ...handlers);
  }

  match(method, pathname) {
    const normalizedPath = pathname.length > 1 ? pathname.replace(/\/$/, '') : pathname;
    const upperMethod = method.toUpperCase();

    for (const route of this.routes) {
      if (route.method !== upperMethod) continue;
      const m = normalizedPath.match(route.regex);
      if (!m) continue;
      const params = {};
      route.paramNames.forEach((name, idx) => {
        params[name] = decodeURIComponent(m[idx + 1]);
      });
      return { handlers: route.handlers, params };
    }
    return null;
  }
}
