const host = "com.local.autoinput.chrome";
let generation = 0;

async function publishActiveTab() {
    const request = ++generation;
    const sampledAt = performance.timeOrigin + performance.now();
    try {
        const window = await chrome.windows.getLastFocused({ windowTypes: ["normal", "popup"] });
        if (!window.focused || request !== generation) return;
        const [tab] = await chrome.tabs.query({ active: true, windowId: window.id });
        if (request !== generation) return;
        const current = await chrome.windows.get(window.id);
        if (!current.focused || request !== generation) return;

        let domain = null;
        if (tab?.url) {
            const url = new URL(tab.url);
            if (url.protocol === "https:" || url.protocol === "http:") domain = url.hostname;
        }
        await chrome.runtime.sendNativeMessage(host, { domain, sampledAt });
    } catch {
        // Chrome might have closed the window, or AutoInput may not be installed or enabled.
    }
}

async function publishForWindow(windowId) {
    try {
        if ((await chrome.windows.get(windowId)).focused) await publishActiveTab();
    } catch {
        // A background window can close before Chrome answers.
    }
}

chrome.tabs.onActivated.addListener(info => publishForWindow(info.windowId));
chrome.tabs.onUpdated.addListener((_id, change, tab) => {
    if (tab.active && change.url !== undefined) publishForWindow(tab.windowId);
});
chrome.windows.onFocusChanged.addListener(windowId => {
    if (windowId === chrome.windows.WINDOW_ID_NONE) {
        ++generation;
    } else {
        publishActiveTab();
    }
});
chrome.runtime.onStartup.addListener(publishActiveTab);
chrome.runtime.onInstalled.addListener(publishActiveTab);
