function formatDownloadSize(bytes) {
    if (bytes < 1000) return `${bytes} B`;

    const [divisor, unit] = bytes < 1000000 ? [1000, "KB"] : [1000000, "MB"];
    const size = (bytes / divisor).toLocaleString("ja-JP", {
        maximumFractionDigits: 2,
    });
    return `${size} ${unit}`;
}

async function showDownloadSize(link) {
    const url = new URL(link.href);
    if (!["http:", "https:"].includes(url.protocol) || url.origin !== location.origin) return;

    try {
        const response = await fetch(url, { method: "HEAD" });
        if (!response.ok) return;

        const length = response.headers.get("Content-Length");
        const encoding = response.headers.get("Content-Encoding");
        if (length === null || (encoding && encoding !== "identity")) return;

        const bytes = Number(length);
        if (!Number.isSafeInteger(bytes) || bytes < 0) return;

        link.after(` (${formatDownloadSize(bytes)})`);
    } catch {
        // サイズを取得できない場合はリンクだけを表示する。
    }
}

for (const link of document.querySelectorAll("a[href][download]")) {
    showDownloadSize(link);
}
