#[path = "../src/qr_code.rs"]
mod qr_code;

use std::time::{SystemTime, UNIX_EPOCH};

#[test]
fn writes_png_with_a_white_quiet_zone() {
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    let directory = std::env::temp_dir().join(format!(
        "selenite-qr-test-{}-{timestamp}",
        std::process::id()
    ));
    std::fs::create_dir_all(&directory).unwrap();
    let path = directory.join("code.png");

    qr_code::write_png("https://example.com", &path).unwrap();

    let image = image::open(&path).unwrap().to_luma8();
    assert_eq!(image.width(), image.height());
    assert_eq!(image.get_pixel(0, 0), &image::Luma([255]));
    assert_eq!(image.get_pixel(32, 32), &image::Luma([0]));
    std::fs::remove_dir_all(directory).unwrap();
}

#[test]
fn rejects_empty_text() {
    let error = qr_code::write_png(" \n", std::path::Path::new("unused.png")).unwrap_err();
    assert!(error.contains("cannot be empty"));
}
