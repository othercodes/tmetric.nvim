local fake = vim.fn.fnamemodify("spec/bin/tmetric", ":p")
local running = '{"entry":{"note":"standup","project":{"id":5,"name":"CLI"}},"elapsed_seconds":3900,"running":true}'
local idle = '{"entry":null,"elapsed_seconds":0,"running":false}'

local tmetric, notes, questions, answer, log

-- calls are the arguments the fake tmetric received, one string per call.
local function calls()
  return vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {}
end

-- wait gives the async commands time to finish until done() holds.
local function wait(done)
  assert.is_true(vim.wait(5000, done, 10), "timed out")
end

before_each(function()
  package.loaded["tmetric"], package.loaded["snacks"] = nil, nil
  tmetric = require("tmetric")
  tmetric.setup({ cmd = fake })
  log = vim.fn.tempname()
  vim.env.TMETRIC_FAKE_LOG, vim.env.TMETRIC_FAKE_STATUS, vim.env.TMETRIC_FAKE_FAIL = log, idle, nil
  notes, questions, answer = {}, {}, 2
  vim.notify = function(msg, level)
    table.insert(notes, { msg = msg, level = level })
  end
  vim.fn.confirm = function(question)
    table.insert(questions, question)
    return answer
  end
end)

describe("setup", function()
  it("keeps the defaults it is not given", function()
    tmetric.setup({ win = { border = "rounded" } })
    assert.are.same({ cmd = "tmetric", win = { border = "rounded" } }, tmetric.config)
  end)

  it("refuses a wrong type", function()
    assert.has_error(function()
      tmetric.setup({ cmd = 1 })
    end)
  end)
end)

describe("status", function()
  it("shows what the CLI says", function()
    tmetric.status()
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("No timer running.", notes[1].msg)
  end)

  it("shows an error when the CLI fails", function()
    vim.env.TMETRIC_FAKE_FAIL = "not logged in"
    tmetric.status()
    wait(function()
      return #notes == 1
    end)
    assert.are.same({ msg = "Error: not logged in", level = vim.log.levels.ERROR }, notes[1])
  end)

  it("says how to install a missing executable", function()
    tmetric.setup({ cmd = "tmetric-not-installed" })
    tmetric.status()
    assert.matches("brew install othercodes/tap/tmetric", notes[1].msg)
    assert.are.equal(vim.log.levels.ERROR, notes[1].level)
  end)
end)

describe("start", function()
  local inputs, picks, prompts

  -- answer queues what the user types and picks: false stands for a
  -- cancelled question, which passes nil.
  local function answer_with(input, pick)
    inputs, picks, prompts = { input }, { pick }, {}
    vim.ui.input = function(opts, on_confirm)
      table.insert(prompts, opts.prompt)
      on_confirm(table.remove(inputs, 1) or nil)
    end
    vim.ui.select = function(items, opts, on_choice)
      table.insert(prompts, opts.prompt .. ": " .. table.concat(vim.tbl_map(opts.format_item, items), ", "))
      local index = table.remove(picks, 1)
      on_choice(index and items[index] or nil)
    end
  end

  it("asks for a description and a project, then starts", function()
    answer_with("write docs", 2)
    tmetric.start()
    wait(function()
      return #notes == 1
    end)
    assert.are.same({ "Description: ", "Project: (no project), CLI · Acme, Docs" }, prompts)
    assert.are.same(
      { "projects list --json", "timer status --json", "timer start write docs --yes --project 5" },
      calls()
    )
    assert.are.equal('Started "write docs"', notes[1].msg)
  end)

  it("starts with no project and no description", function()
    answer_with("", 1)
    tmetric.start()
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("timer start  --yes", calls()[3])
  end)

  it("starts nothing when a question is cancelled", function()
    answer_with(false, 2)
    tmetric.start()
    assert.are.same({}, calls())

    answer_with("write docs", false)
    tmetric.start()
    wait(function()
      return #prompts == 2
    end)
    assert.are.same({ "projects list --json" }, calls())
  end)

  it("asks before it stops the running timer", function()
    vim.env.TMETRIC_FAKE_STATUS = running
    answer_with("write docs", 3)
    tmetric.start()
    wait(function()
      return #questions == 1
    end)
    assert.are.equal('Stop "standup" · CLI (1h05m) and start "write docs"?', questions[1])
    assert.are.same({ "projects list --json", "timer status --json" }, calls())

    answer = 1
    answer_with("write docs", 3)
    tmetric.start()
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("timer start write docs --yes --project 6", calls()[5])
  end)
end)

describe("stop", function()
  it("says when no timer runs", function()
    tmetric.stop()
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("No timer running.", notes[1].msg)
    assert.are.same({}, questions)
  end)

  it("stops only after a yes", function()
    vim.env.TMETRIC_FAKE_STATUS = running:gsub("3900", "2700")
    tmetric.stop()
    wait(function()
      return #questions == 1
    end)
    assert.are.equal('Stop "standup" · CLI (45m)?', questions[1])
    assert.are.same({ "timer status --json" }, calls())

    answer = 1
    tmetric.stop()
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("timer stop --yes", calls()[3])
    assert.are.equal('Stopped "standup"', notes[1].msg)
  end)

  it("describes a timer with no project", function()
    vim.env.TMETRIC_FAKE_STATUS = '{"entry":{"startTime":"2026-11-27T09:00:00"},"elapsed_seconds":60,"running":true}'
    tmetric.stop()
    wait(function()
      return #questions == 1
    end)
    assert.are.equal('Stop "" (1m)?', questions[1])
  end)
end)

describe("open", function()
  it("needs snacks.nvim", function()
    package.loaded["snacks"] = nil
    package.preload["snacks"] = function()
      error("not installed")
    end
    tmetric.open()
    package.preload["snacks"] = nil
    assert.matches("needs snacks.nvim", notes[1].msg)
  end)

  it("runs tmetric ui in a Snacks terminal", function()
    local opened
    package.loaded["snacks"] = {
      terminal = function(cmd, opts)
        opened = { cmd = cmd, opts = opts }
      end,
    }
    tmetric.setup({ cmd = fake, win = { border = "rounded" } })
    tmetric.open()
    assert.are.same({ cmd = { fake, "ui" }, opts = { win = { border = "rounded" } } }, opened)
  end)

  it("does not open without the executable", function()
    local opened = false
    package.loaded["snacks"] = {
      terminal = function()
        opened = true
      end,
    }
    tmetric.setup({ cmd = "tmetric-not-installed" })
    tmetric.open()
    assert.is_false(opened)
  end)
end)

describe(":Tmetric", function()
  vim.g.loaded_tmetric = nil
  dofile("plugin/tmetric.lua")

  it("runs a subcommand", function()
    vim.cmd("Tmetric  status ")
    wait(function()
      return #notes == 1
    end)
    assert.are.same({ "timer status" }, calls())
  end)

  it("opens the UI with no subcommand", function()
    local opened = false
    package.loaded["snacks"] = {
      terminal = function()
        opened = true
      end,
    }
    vim.cmd("Tmetric")
    assert.is_true(opened)
  end)

  it("refuses an unknown subcommand", function()
    vim.cmd("Tmetric pause")
    assert.are.equal("Tmetric: unknown subcommand pause", notes[1].msg)
  end)

  it("completes the subcommand only", function()
    assert.are.same({ "start", "status", "stop", "ui" }, vim.fn.getcompletion("Tmetric ", "cmdline"))
    assert.are.same({ "start", "status", "stop" }, vim.fn.getcompletion("Tmetric s", "cmdline"))
    assert.are.same({}, vim.fn.getcompletion("Tmetric start s", "cmdline"))
  end)

  it("has a <Plug> mapping per subcommand", function()
    vim.api.nvim_feedkeys(vim.keycode("<Plug>(TmetricStatus)"), "x", false)
    wait(function()
      return #notes == 1
    end)
    assert.are.equal("No timer running.", notes[1].msg)
    for _, plug in ipairs({ "TmetricUi", "TmetricStart", "TmetricStop" }) do
      assert.are_not.equal("", vim.fn.maparg("<Plug>(" .. plug .. ")", "n"))
    end
  end)

  it("loads once", function()
    vim.g.loaded_tmetric = true
    vim.api.nvim_del_user_command("Tmetric")
    dofile("plugin/tmetric.lua")
    assert.are.equal(0, vim.fn.exists(":Tmetric"))
  end)
end)

describe("health", function()
  local reports

  before_each(function()
    reports = {}
    for _, kind in ipairs({ "start", "ok", "error" }) do
      vim.health[kind] = function(msg)
        table.insert(reports, kind .. ": " .. msg)
      end
    end
  end)

  it("reports Neovim, the executable and snacks", function()
    package.loaded["snacks"] = {}
    require("tmetric.health").check()
    assert.are.equal("ok: tmetric version v0.1.0", reports[3])
    assert.are.equal("ok: snacks.nvim found", reports[4])
  end)

  it("reports what is missing", function()
    tmetric.setup({ cmd = "tmetric-not-installed" })
    package.preload["snacks"] = function()
      error("not installed")
    end
    require("tmetric.health").check()
    package.preload["snacks"] = nil
    assert.are.equal("error: tmetric-not-installed not found", reports[3])
    assert.matches("^error: snacks.nvim not found", reports[4])
  end)
end)
