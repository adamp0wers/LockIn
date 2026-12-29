// Browser-only controls surrounding the Lua preview. No network or clipboard required.
"use strict";
const assert = require("node:assert/strict");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { chromium } = require("playwright");

async function verify(browser) {
    const page = await browser.newPage({ viewport: { width: 1480, height: 940 } });
    const errors = [];
    page.on("pageerror", e => errors.push(e.message));
    page.setDefaultTimeout(7000);
    await page.context().setOffline(true);
    const file = process.env.EC_PREVIEW || path.resolve(__dirname, "../dist/EncounterCoordinator-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(() => window.ecPreviewReady);
    const bar = page.locator(".bar");
    const view = name => bar.locator('button[data-view="' + name + '"]');
    const selected = async name => {
        assert.equal(await bar.locator('[data-view][aria-pressed="true"]').getAttribute("data-view"), name);
        assert.equal(await page.locator("#pair").getAttribute("data-view"), name);
        for (const side of ["leader", "viewer"]) {
            assert.equal(await page.locator("#" + side + " canvas").isVisible(), name === side || name === "both");
        }
    };
    const tip = async selector => {
        await page.waitForFunction(s => getComputedStyle(document.querySelector(s), "::after").visibility === "visible", selector);
    };
    assert.equal((await bar.innerText()).trim(), "");
    assert.equal(await bar.evaluate(el => el.inert), false);
    await selected("leader");
    for (const name of ["Pass raid lead", "Raid leader", "Both views", "Raid member", "Restart preview", "Copy map", "Save PNG"]) {
        assert.ok(await bar.getByRole("button", { name, exact: true }).isVisible(), name);
    }
    await page.locator("#minimap").focus();
    await page.keyboard.press("Tab");
    await tip("#assistant:focus-visible");
    await page.keyboard.press("Tab");
    await tip("#handoff:focus-visible");
    await page.keyboard.press("Tab");
    await tip("button[data-view=leader]:focus-visible");
    await page.keyboard.press("Tab");
    await page.keyboard.press("Enter");
    await selected("both");
    const assistant = bar.locator("#assistant");
    const role = async enabled => {
        const rank = enabled ? "Assistant" : "Member";
        await page.waitForFunction(on => window.ecPreviewInfo(2).assistant === on, enabled);
        assert.equal(await assistant.getAttribute("aria-pressed"), String(enabled));
        assert.equal(await page.locator("#viewer .role").innerText(), rank);
        assert.equal(await view("viewer").getAttribute("aria-label"), "Raid " + rank.toLowerCase());
        assert.equal(await page.evaluate(() => window.ecPreviewInfo(1).assistant), false);
        await selected("both");
    };
    await role(false);
    await assistant.hover();
    await tip("#assistant");
    await assistant.click();
    await role(true);
    await assistant.press("Space");
    await role(false);
    console.log("PASS  promote and demote only the second client by pointer and keyboard");
    await view("viewer").hover();
    await tip("button[data-view=viewer]");
    await view("viewer").click();
    await selected("viewer");
    await view("leader").click();
    await selected("leader");
    const lock = bar.getByRole("checkbox", { name: "Simulate boss fight" });
    await lock.check();
    await page.waitForFunction(() => window.ecPreviewStatus().endsWith(",locked"));
    await tip(".fight");
    assert.match(await bar.locator(".fight").evaluate(el => getComputedStyle(el, "::after").content), /End/);
    await lock.uncheck();
    await page.waitForFunction(() => window.ecPreviewStatus().endsWith(",open"));
    await page.locator("#minimap").click({ button: "right" });
    assert.equal(await bar.locator("#copyMap").isVisible(), false);
    await page.keyboard.press("Escape");
    await bar.locator("#copyMap").waitFor();
    console.log("PASS  icon labels, tooltips, keyboard selection, lock and minimap settings");

    for (const width of [1850, 1480, 820, 531, 526, 425, 390, 371, 370, 340, 339, 320, 311, 310, 280]) {
        await page.setViewportSize({ width, height: 900 });
        const buttons = await bar.locator("[data-tip]:visible").evaluateAll(nodes => nodes.map(node => {
            const { left, right, top, bottom } = node.getBoundingClientRect();
            return { left, right, top, bottom };
        }));
        const h = (await bar.boundingBox()).height;
        assert.ok(h <= 48);
        assert.equal(buttons.length, 10);
        for (const [i, b] of buttons.entries()) {
            assert.ok(b.left >= (buttons[i - 1]?.right || 0) && b.right <= width, "Toolbar overlap at " + width);
            assert.ok(b.top >= 0 && b.bottom <= h);
            assert.ok(b.right - b.left >= 28 && b.bottom - b.top >= 28);
        }
        if (width >= 425) assert.ok(Math.abs((buttons[4].left + buttons[4].right - width) / 2) < 1);
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    }
    assert.deepEqual(errors, []);
    console.log("PASS  single-row toolbar, 280–1850 px");
}

(async () => {
    const browser = await chromium.launch({
        headless: true,
        channel: process.env.EC_BROWSER || (process.platform === "win32" ? "msedge" : undefined)
    });
    try { await verify(browser); }
    finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
