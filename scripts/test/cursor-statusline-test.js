#!/usr/bin/env node
// statusline.js が RunCat Neo 用スナップショットを正しく書き出すかを検証する

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT_DIR = path.resolve(__dirname, '..', '..');
const STATUSLINE = path.join(ROOT_DIR, 'ai', 'cursor', '.cursor', 'statusline.js');
const FIXTURE = path.join(__dirname, 'fixtures', 'cursor-statusline-payload.json');

let failures = 0;
function check(name, cond, detail) {
  if (cond) {
    console.log(`  ok   ${name}`);
  } else {
    failures++;
    console.log(`  FAIL ${name}${detail ? `\n     -> ${detail}` : ''}`);
  }
}

function run(payload) {
  const outFile = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'runcat-test-')), 'runcat-usage.json');
  const stdout = execFileSync(STATUSLINE, {
    input: JSON.stringify(payload),
    encoding: 'utf-8',
    env: { ...process.env, RUNCAT_OUT_FILE: outFile }
  });
  const snapshot = fs.existsSync(outFile) ? JSON.parse(fs.readFileSync(outFile, 'utf-8')) : null;
  return { stdout, snapshot };
}

function plain(text) {
  return text.replace(/\x1b\[[0-9;]*m/g, '');
}

function row(snapshot, title) {
  return (snapshot.metrics || []).find(m => m.title === title);
}

const base = JSON.parse(fs.readFileSync(FIXTURE, 'utf-8'));
const expectedCtx = base.context_window.used_percentage;
const expectedModel = 'Composer 2.5 Thinking';

console.log('case 1: 通常の payload');
{
  const { stdout, snapshot } = run(base);

  check('スナップショットが書き出される', snapshot !== null);
  if (snapshot) {
    check('title が Cursor', snapshot.title === 'Cursor', snapshot.title);
    check('symbol が設定されている', typeof snapshot.symbol === 'string' && snapshot.symbol.length > 0);

    const model = row(snapshot, 'Model');
    check('Model 行に表示名と param_summary が入る',
      model && model.formattedValue === expectedModel, JSON.stringify(model));

    const ctx = row(snapshot, 'Context');
    check(`Context 行が ${expectedCtx.toFixed(1)}%`,
      ctx && ctx.formattedValue === `${expectedCtx.toFixed(1)}%`, JSON.stringify(ctx));
  }

  const line = plain(stdout.trim());
  check('ステータスラインにモデル名が入る', line.includes('Composer 2.5'));
  check('ステータスラインに Context が入る', line.includes(`Context ${expectedCtx.toFixed(1)}% used`));
  check('ステータスラインに worktree 名が入る', line.includes('pet-panel'));
  check('ステータスラインに session_id が入る', line.includes('abc123'));
}

console.log('');
if (failures > 0) {
  console.log(`${failures} failed`);
  process.exit(1);
}
console.log('all passed');
