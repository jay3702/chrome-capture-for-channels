// Fixes a lock leak in puppeteer-stream 3.0.21: getStream() took a global lock
// and only released it on success, so one failed capture (e.g. the tab closed
// mid-tune) made every later getStream() call hang until the process restarted.
// Each locked section now always releases, and fails after 15s if Chrome stalls.
const fs = require('fs')
const file =
  process.argv[2] || require('path').join(__dirname, 'node_modules/puppeteer-stream/dist/PuppeteerStream.js')
let src = fs.readFileSync(file, 'utf8')

if (src.includes('async function withLock(')) {
  console.log('puppeteer-stream already patched')
  process.exit(0)
}

function replaceOnce(from, to) {
  if (src.split(from).length !== 2) {
    console.error('puppeteer-stream patch does not apply (library changed?). Expected exactly one match of:\n' + from)
    process.exit(1)
  }
  src = src.replace(from, () => to)
}

replaceOnce(
  `async function getStream(page, opts) {`,
  `async function withLock(fn) {
    await lock();
    let timer;
    try {
        return await Promise.race([
            fn(),
            new Promise((_, reject) => {
                timer = setTimeout(() => reject(new Error("tab capture timed out after 15s")), 15000);
            }),
        ]);
    }
    finally {
        clearTimeout(timer);
        unlock();
    }
}
async function getStream(page, opts) {`
)
replaceOnce(
  `    await lock();
    await page.bringToFront();
    const [tab] = await extension.evaluate(async (x) => {
        // @ts-ignore
        return chrome.tabs.query(x);
    }, opts.tabQuery || {
        active: true,
    });
    unlock();`,
  `    const [tab] = await withLock(async () => {
    await page.bringToFront();
    return extension.evaluate(async (x) => {
        // @ts-ignore
        return chrome.tabs.query(x);
    }, opts.tabQuery || {
        active: true,
    });
    });`
)
replaceOnce(
  `    await lock();
    await page.bringToFront();
    await assertExtensionLoaded(extension, retryPolicy);`,
  `    try {
    await withLock(async () => {
    await page.bringToFront();
    await assertExtensionLoaded(extension, retryPolicy);`
)
replaceOnce(
  `{ index, tabId: tab.id }));
    unlock();
    return stream;`,
  `{ index, tabId: tab.id }));
    });
    }
    catch (e) {
        (await exports.wss).off("connection", onConnection);
        throw e;
    }
    return stream;`
)
fs.writeFileSync(file, src)
console.log('patched', file)
