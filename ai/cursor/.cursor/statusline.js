#!/usr/bin/env node

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

// 基本 ANSI カラーはターミナルのパレットで原色になるため、Codex と同じく 24bit で指定する
const RESET = '\x1b[0m';
const rgb = (r, g, b) => `\x1b[38;2;${r};${g};${b}m`;

const MUTED = rgb(107, 115, 148);
const DIRECTORY = rgb(158, 206, 106);
const BRANCH = rgb(122, 162, 247);
const WORKTREE = rgb(187, 154, 247);
const CONTEXT = rgb(169, 177, 214);
const CONTEXT_WARN = rgb(224, 175, 104);
const CONTEXT_DANGER = rgb(247, 118, 142);
const SEPARATOR = `${MUTED} · ${RESET}`;

let input = '';
process.stdin.on('data', chunk => input += chunk);
process.stdin.on('end', () => {
  try {
    const data = JSON.parse(input);

    const modelLabel = formatModel(data.model);
    const currentDir = data.workspace?.current_dir || data.cwd || '.';
    const dirName = path.basename(currentDir);
    const sessionId = data.session_id;

    let branch = '';
    if (currentDir && fs.existsSync(path.join(currentDir, '.git'))) {
      try {
        const branchName = execSync('git --no-optional-locks branch --show-current 2>/dev/null', {
          cwd: currentDir,
          encoding: 'utf-8'
        }).trim();
        if (branchName) branch = branchName;
      } catch (e) {
        // Gitコマンドエラーは無視
      }
    }

    writeRunCatSnapshot(data, modelLabel);

    const percentage = contextPercentage(data);

    let percentageColor = CONTEXT;
    if (percentage >= 56) percentageColor = CONTEXT_WARN;
    if (percentage >= 72) percentageColor = CONTEXT_DANGER;

    const segments = [modelLabel, `${DIRECTORY}${dirName}${RESET}`];
    if (branch) segments.push(`${BRANCH}${branch}${RESET}`);
    if (data.worktree?.name) {
      segments.push(`${WORKTREE}${data.worktree.name}${RESET}`);
    }
    segments.push(`${percentageColor}Context ${percentage.toFixed(1)}% used${RESET}`);
    if (sessionId) segments.push(`${MUTED}${sessionId}${RESET}`);

    console.log(segments.join(SEPARATOR));
  } catch (error) {
    console.log('[Cursor]');
  }
});

function formatModel(model) {
  if (!model?.display_name) return 'Unknown';

  const parts = [model.display_name];
  const summary = model.param_summary?.trim();
  if (summary) parts.push(summary.replace(/^\(|\)$/g, ''));
  if (model.max_mode) parts.push('MAX');
  return parts.join(' ');
}

function contextPercentage(data) {
  const used = data.context_window?.used_percentage;
  if (typeof used === 'number') {
    return Math.min(100, roundPercent(used));
  }

  const windowSize = data.context_window?.context_window_size;
  const tokens = data.context_window?.total_input_tokens;
  if (typeof tokens === 'number' && typeof windowSize === 'number' && windowSize > 0) {
    return Math.min(100, roundPercent((tokens / windowSize) * 100));
  }

  return 0;
}

function writeRunCatSnapshot(data, modelLabel) {
  try {
    const outPath = process.env.RUNCAT_OUT_FILE ||
      path.join(process.env.HOME, '.cursor', 'runcat-usage.json');

    const usedPercentage = data.context_window?.used_percentage;
    const metrics = [];

    if (modelLabel) {
      metrics.push({ title: 'Model', formattedValue: modelLabel });
    }

    const contextMetric = buildPercentMetric('Context', usedPercentage);
    if (contextMetric) metrics.push(contextMetric);

    const snapshot = {
      title: 'Cursor',
      symbol: 'cursorarrow.rays',
      metrics,
      lastUpdatedDate: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z')
    };

    const outDir = path.dirname(outPath);
    fs.mkdirSync(outDir, { recursive: true });
    const tmpPath = path.join(outDir, `.runcat-${process.pid}.tmp`);
    fs.writeFileSync(tmpPath, JSON.stringify(snapshot));
    fs.renameSync(tmpPath, outPath);
  } catch (e) {
    // RunCat連携の失敗でステータスラインを壊さない
  }
}

function roundPercent(percentage) {
  return Math.round(percentage * 10) / 10;
}

function buildPercentMetric(title, percentage) {
  if (typeof percentage !== 'number') return null;

  const rounded = roundPercent(percentage);

  return {
    title,
    formattedValue: `${rounded.toFixed(1)}%`,
    normalizedValue: Math.min(1, Math.max(0, rounded / 100))
  };
}
