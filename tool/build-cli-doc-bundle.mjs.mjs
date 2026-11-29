import fs from 'node:fs';
import path from 'node:path';

const ROOT_DIR = process.cwd();

const versionsPath = path.join(ROOT_DIR, 'website', 'versions.json');
const versions = fs.existsSync(versionsPath)
  ? JSON.parse(fs.readFileSync(versionsPath, 'utf8'))
  : [];
const latestVersion = versions[0];

const SOURCE_DOCS_DIR = latestVersion
  ? path.join(ROOT_DIR, 'website', 'versioned_docs', `version-${latestVersion}`)
  : path.join(ROOT_DIR, 'website', 'docs');

const BUNDLE_DIR = path.join(ROOT_DIR, 'cli-doc-bundle');
const CLI_TARGET_DIR = path.join(BUNDLE_DIR, '.fsda', 'cli');


const EXCLUDED_FILES = new Set(['releases.md']);

function copyDocs(srcDir, destDir, baseRelative = '') {
  if (!fs.existsSync(srcDir)) return [];

  fs.mkdirSync(destDir, { recursive: true });
  const entries = fs.readdirSync(srcDir, { withFileTypes: true });
  let collected = [];

  for (const entry of entries) {
    if (EXCLUDED_FILES.has(entry.name)) continue;

    const srcPath = path.join(srcDir, entry.name);
    const destPath = path.join(destDir, entry.name);
    const relPath = baseRelative ? `${baseRelative}/${entry.name}` : entry.name;

    if (entry.isDirectory()) {
      collected = collected.concat(copyDocs(srcPath, destPath, relPath));
    } else if (entry.isFile() && (entry.name.endsWith('.md') || entry.name.endsWith('.mdx'))) {
      let content = fs.readFileSync(srcPath, 'utf8');

      content = content.replace(/^---[\s\S]*?---\n+/, '');
      const cleanDestPath = destPath.replace(/\.mdx$/, '.md');
      const cleanRelPath = relPath.replace(/\.mdx$/, '.md');

      fs.writeFileSync(cleanDestPath, content.trim() + '\n', 'utf8');
      collected.push(cleanRelPath);
    }
  }

  return collected;
}

function build() {
  if (fs.existsSync(BUNDLE_DIR)) {
    fs.rmSync(BUNDLE_DIR, { recursive: true, force: true });
  }
  fs.mkdirSync(CLI_TARGET_DIR, { recursive: true });

  const indexedPaths = copyDocs(SOURCE_DOCS_DIR, CLI_TARGET_DIR);

  const indexContent = `# FSDA CLI Documentation Index (${latestVersion ? `v${latestVersion}` : 'latest'})

This directory contains the official command reference, flags, and YAML plan schemas for **\`fsda_cli\`**.

## All CLI Reference Documents
${indexedPaths.map((p) => `- \`${p}\``).join('\n')}
`;

  fs.writeFileSync(path.join(CLI_TARGET_DIR, 'README.md'), indexContent, 'utf8');

  console.log(
    `✅ CLI bundle built successfully from ${path.relative(ROOT_DIR, SOURCE_DOCS_DIR)} (${indexedPaths.length} files).`
  );
}

build();
