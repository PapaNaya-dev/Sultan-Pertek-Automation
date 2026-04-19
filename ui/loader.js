function runPertekPalette() {
    try {
        Acad.Application.addPalette("SULTAN PERTEK v6.3", "file:///D:/project_eric/CAD/ui/pertek_ui.html");
    } catch (e) {
        console.error("Gagal memuat palette: " + e.message);
    }
}

runPertekPalette();
