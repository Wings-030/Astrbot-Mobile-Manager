"""Read route contracts from the pinned Git tree without importing AstrBot."""

import ast
import re
import subprocess


METHODS = {'get', 'post', 'put', 'patch', 'delete', 'options', 'head', 'trace'}


def name(node):
    return node.id if isinstance(node, ast.Name) else None


def keywords(call):
    return {item.arg: item.value for item in call.keywords}


def dependencies(node):
    return [call.args[0] for call in ast.walk(node)
            if isinstance(call, ast.Call) and name(call.func) == 'Depends' and call.args]


def source(repo, sha, path):
    return subprocess.check_output(['git', '-C', str(repo), 'show', f'{sha}:{path}'])


def route_contracts(repo, sha, key_scopes):
    base = 'astrbot/dashboard/api/'
    paths = subprocess.check_output(
        ['git', '-C', str(repo), 'ls-tree', '-r', '--name-only', sha, base], text=True,
    ).splitlines()
    contracts = {}
    for path in paths:
        module = ast.parse(source(repo, sha, path), filename=path)
        prefixes = {}
        router_dependencies = {}
        scope_functions = {}
        for node in module.body:
            if (isinstance(node, ast.Assign) and isinstance(node.value, ast.Call)
                    and name(node.value.func) == 'ScopeDependency'):
                scope_functions[name(node.targets[0])] = ast.literal_eval(node.value.args[0])
            if (isinstance(node, ast.Assign) and isinstance(node.value, ast.Call)
                    and name(node.value.func) == 'APIRouter'):
                router = name(node.targets[0])
                options = keywords(node.value)
                prefixes[router] = ast.literal_eval(options.get('prefix', ast.Constant('')))
                router_dependencies[router] = dependencies(node.value)
            if isinstance(node, ast.AsyncFunctionDef):
                for call in ast.walk(node):
                    if (isinstance(call, ast.Call) and name(call.func) == 'require_scope'
                            and isinstance(call.args[1], ast.Constant)):
                        scope_functions[node.name] = call.args[1].value

        def add(router, method, pattern, node, options=None):
            if router not in prefixes or not isinstance(pattern, ast.Constant):
                return
            v1 = router == 'router' and not path.endswith('/static_files.py')
            actual_path = ('/api/v1' if v1 else '') + prefixes[router] + pattern.value
            wire_path = re.sub(r':\w+(?=})', '', actual_path)
            scope = None
            authentication = 'public'
            depends = router_dependencies[router] + dependencies(node.args)
            if options and 'dependencies' in options:
                depends += dependencies(options['dependencies'])
            for dep in depends:
                dependency = name(dep)
                if dependency in scope_functions:
                    scope = scope_functions[dependency]
                if isinstance(dep, ast.Call) and name(dep.func) == 'ScopeDependency':
                    scope = ast.literal_eval(dep.args[0])
                if dependency in {'require_dashboard_user', 'require_dashboard_or_plugin_page_user'}:
                    authentication = 'dashboard'
                if dependency == 'optional_system_auth':
                    authentication, scope = 'optionalDashboard', 'system'
                if dependency == 'require_plugin_view_token':
                    authentication = 'scopedToken'
            if scope and authentication == 'public':
                authentication = 'dashboardOrDeveloper' if scope in key_scopes else 'dashboard'
            key = f'{method.upper()} {wire_path}'
            if key in contracts:
                raise ValueError(f'Duplicate upstream route: {key}')
            contracts[key] = {
                'source': f'{path}:{node.lineno}', 'handler': node.name,
                'authentication': authentication, 'scope': scope,
                'greedyParameters': re.findall(r'{(\w+):path}', actual_path),
            }

        functions = {n.name: n for n in module.body if isinstance(n, ast.AsyncFunctionDef)}
        for node in functions.values():
            for dec in node.decorator_list:
                if not isinstance(dec, ast.Call) or not isinstance(dec.func, ast.Attribute) or not dec.args:
                    continue
                router, method = name(dec.func.value), dec.func.attr
                if method in METHODS or method == 'websocket':
                    add(router, 'get' if method == 'websocket' else method,
                        dec.args[0], node, keywords(dec))
                if method == 'api_route':
                    for verb in ast.literal_eval(keywords(dec)['methods']):
                        add(router, verb.lower(), dec.args[0], node, keywords(dec))
        for node in module.body:
            if not isinstance(node, ast.Expr) or not isinstance(node.value, ast.Call):
                continue
            call = node.value
            if (isinstance(call.func, ast.Attribute) and call.func.attr == 'add_api_route'
                    and len(call.args) >= 2 and name(call.args[1]) in functions):
                for verb in ast.literal_eval(keywords(call)['methods']):
                    add(name(call.func.value), verb.lower(), call.args[0],
                        functions[name(call.args[1])], keywords(call))
    return contracts
