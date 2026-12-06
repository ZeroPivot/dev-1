use std::path::Path;

use image::{GrayImage, Luma};
use qrcode::{Color, QrCode};

const MODULE_SCALE: u32 = 8;
const QUIET_ZONE: u32 = 4;

pub fn write_png(text: &str, path: &Path) -> Result<(), String> {
    if text.trim().is_empty() {
        return Err("QR code text cannot be empty".to_owned());
    }

    let code = QrCode::new(text.as_bytes())
        .map_err(|error| format!("text cannot be encoded as a QR code: {error}"))?;
    let modules = code.width() as u32;
    let dimension = (modules + QUIET_ZONE * 2) * MODULE_SCALE;
    let mut image = GrayImage::from_pixel(dimension, dimension, Luma([255]));

    for y in 0..modules {
        for x in 0..modules {
            if code[(x as usize, y as usize)] != Color::Dark {
                continue;
            }
            let left = (x + QUIET_ZONE) * MODULE_SCALE;
            let top = (y + QUIET_ZONE) * MODULE_SCALE;
            for pixel_y in top..top + MODULE_SCALE {
                for pixel_x in left..left + MODULE_SCALE {
                    image.put_pixel(pixel_x, pixel_y, Luma([0]));
                }
            }
        }
    }

    image
        .save(path)
        .map_err(|error| format!("could not save QR code image: {error}"))
}
