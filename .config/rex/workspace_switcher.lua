local terminal = "com.superlogical.terminal"
local shell = terminal .. ".shell"
local jj_template = 'name ++ "\\t" ++ if(root, root) ++ "\\n"'

local function basename(path)
  return path:gsub("/+$", ""):match("([^/]+)$") or path
end

local function shorten_home(path)
  local home = os.getenv("HOME")
  if home ~= nil and path:sub(1, #home + 1) == home .. "/" then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

local function is_within(path, root)
  return path == root or path:sub(1, #root + 1) == root .. "/"
end

local function lines(text)
  return (text .. "\n"):gmatch("(.-)\n")
end

local function exec_in_zsh(argv, opts)
  local cmd = { "zsh", "-c", 'exec "$0" "$@"' }
  for _, arg in ipairs(argv) do cmd[#cmd + 1] = arg end
  return rex.exec(cmd, opts)
end

local function process_cwd(info)
  if info == nil then return nil end
  local p = info.foreground or info.child
  return (p and p.cwd) or (info.child and info.child.cwd)
end

local function git_worktrees(cwd)
  local r = exec_in_zsh({ "git", "worktree", "list", "--porcelain" }, { cwd = cwd, timeout = 5 })
  if r == nil or not r.ok then return {} end
  local entries = {}
  local entry = nil
  for line in lines(r.stdout) do
    local path = line:match("^worktree (.+)$")
    if path ~= nil then
      entry = { path = path, name = basename(path) }
      entries[#entries + 1] = entry
    elseif entry ~= nil then
      local branch = line:match("^branch refs/heads/(.+)$")
      if branch ~= nil then
        entry.branch = branch
      elseif line == "detached" then
        entry.branch = "detached"
      elseif line == "bare" or line:match("^prunable") then
        entry.unusable = true
      end
    end
  end
  local usable = {}
  for _, e in ipairs(entries) do
    if not e.unusable then usable[#usable + 1] = e end
  end
  return usable
end

local jj_store_owner_script = [=[
root=$(jj workspace root --ignore-working-copy) || exit 1
repo="$root/.jj/repo"
if [[ -d $repo ]]; then
  print -r -- $root
elif [[ -f $repo ]]; then
  store=$(<$repo)
  [[ $store == /* ]] || store="$root/.jj/$store"
  [[ -d $store ]] || exit 1
  print -r -- ${store:A:h:h}
else
  exit 1
fi
]=]

local function jj_store_owner(cwd)
  local r = rex.exec({ "zsh", "-c", jj_store_owner_script }, { cwd = cwd, timeout = 5 })
  if r == nil or not r.ok then return nil end
  local path = r.stdout:match("^(.-)\n*$")
  if path == "" then return nil end
  return path
end

local function jj_workspaces(cwd)
  local r = exec_in_zsh(
    { "jj", "workspace", "list", "--ignore-working-copy", "--color=never", "-T", jj_template },
    { cwd = cwd, timeout = 5 }
  )
  if r == nil or not r.ok then return {} end
  local entries = {}
  for line in lines(r.stdout) do
    local name, path = line:match("^(.-)\t(.*)$")
    if name == "default" and path == "" then
      path = jj_store_owner(cwd) or ""
    end
    if name ~= nil and path ~= "" then
      entries[#entries + 1] = { name = name, path = path }
    end
  end
  return entries
end

local function collect_workspaces(cwd)
  local by_path = {}
  local ordered = {}
  for _, wt in ipairs(git_worktrees(cwd)) do
    local ws = { path = wt.path, name = wt.name, branch = wt.branch, git = true }
    by_path[wt.path] = ws
    ordered[#ordered + 1] = ws
  end
  for _, jw in ipairs(jj_workspaces(cwd)) do
    local ws = by_path[jw.path]
    if ws == nil then
      ws = { path = jw.path }
      by_path[jw.path] = ws
      ordered[#ordered + 1] = ws
    end
    ws.name = jw.name
    ws.jj = true
  end
  return ordered
end

local function owning_workspace(path, workspaces)
  local best = nil
  for _, ws in ipairs(workspaces) do
    if is_within(path, ws.path) and (best == nil or #ws.path > #best.path) then
      best = ws
    end
  end
  return best
end

local function find_window(session_id, target, workspaces)
  local view, err = rex.session.view{ session_id = session_id }
  if view == nil then error(err, 0) end
  local fallback = nil
  for _, win in ipairs(view.windows or {}) do
    for _, layer in ipairs(win.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == terminal then
          local info = rex.call(terminal .. ".process", {
            session_id = session_id,
            block_id = block.block_id,
            args = {},
          })
          local cwd = process_cwd(info)
          if cwd ~= nil and owning_workspace(cwd, workspaces) == target then
            if win.label == target.name then return win.window_id end
            fallback = fallback or win.window_id
          end
        end
      end
    end
  end
  return fallback
end

local function open_workspace(session_id, target, workspaces)
  local window_id = find_window(session_id, target, workspaces)
  if window_id ~= nil then
    local _, err = rex.session.focus_window{ session_id = session_id, window_id = window_id }
    if err ~= nil then error(err, 0) end
    return { window_id = window_id, created = false }
  end

  local created, err = rex.session.new_window{
    session_id = session_id,
    window_label = target.name,
    layout = rex.layout.block{
      flavor = shell,
      label = target.name,
      options = { cwd = target.path },
    },
  }
  if created == nil then error(err, 0) end
  return { window_id = created.window_id, created = true }
end

local function build_items(workspaces, current)
  local items = {}
  for _, ws in ipairs(workspaces) do
    local kinds = {}
    if ws.git then kinds[#kinds + 1] = "git" .. (ws.branch and (": " .. ws.branch) or "") end
    if ws.jj then kinds[#kinds + 1] = "jj" end
    if ws == current then kinds[#kinds + 1] = "current" end
    items[#items + 1] = {
      id = ws.path,
      title = ws.name,
      subtitle = shorten_home(ws.path),
      detail = table.concat(kinds, " · "),
      icon = ws == current and "star" or "folder",
    }
  end
  return items
end

rex.action{
  name = "switch_workspace",
  title = "Switch Workspace…",
  description = "Pick a git worktree or jj workspace of the focused pane's repository and go to its tab, opening one if none exists.",
  category = "Tab",
  keywords = "git worktree jj jujutsu workspace switch tab directory",
  run = function(ctx, args)
    local info, err = rex.block.call(terminal, "process", {})
    if info == nil then error(err, 0) end
    local cwd = process_cwd(info)
    if cwd == nil then error("The focused pane has no working directory.", 0) end

    local workspaces = collect_workspaces(cwd)
    if #workspaces == 0 then
      error("No git worktree or jj workspace contains " .. shorten_home(cwd) .. ".", 0)
    end

    local chosen, why, detail = rex.ui.pick{
      title = "Switch Workspace",
      placeholder = "Filter by name, path, or branch",
      items = build_items(workspaces, owning_workspace(cwd, workspaces)),
    }
    if chosen == nil then
      if why ~= "cancelled" and why ~= "timeout" then
        rex.log("warn", "switch_workspace: " .. tostring(why) .. " " .. tostring(detail))
      end
      return
    end

    local target = nil
    for _, ws in ipairs(workspaces) do
      if ws.path == chosen then target = ws end
    end
    if target == nil then return end

    local opened = open_workspace(ctx.session_id, target, workspaces)
    if opened.created then
      -- The app sometimes ignores session.select for a window it hasn't received yet, leaving the new tab in the background.
      rex.exec({ "sleep", "0.3" })
    end
    rex.client.queue("session.select", {
      session_id = ctx.session_id,
      window_id = opened.window_id,
    })
    return opened
  end,
}

return {
  collect_workspaces = collect_workspaces,
  open_workspace = open_workspace,
}
