const { createRequire } = require("node:module");

async function main() {
  const [file, executable, source] = process.argv.slice(2);
  // Svelte's language server can use a project Prettier without a local plugin.
  const fromTool = createRequire(executable);
  const modulePath = source === "svelte"
    ? require.resolve("prettier", { paths: [require("node:path").dirname(file), executable] })
    : fromTool.resolve("prettier");
  const prettier = require(modulePath);
  const options = await prettier.resolveConfig(file, { editorconfig: true });
  const { tabWidth = 2, useTabs = false } = options ?? {};
  if (!Number.isInteger(tabWidth) || tabWidth < 1 || tabWidth > 9999 || typeof useTabs !== "boolean") {
    throw new Error("Invalid tabWidth or useTabs");
  }
  process.stdout.write("\n" + JSON.stringify({ tabWidth, useTabs }));
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
