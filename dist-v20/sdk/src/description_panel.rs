use raylib::prelude::*;

use crate::{
    BUTTON_BG, BUTTON_HOVER_BG, BUTTON_TEXT, DIALOG_BG, DIALOG_BORDER, VIEWER_TEXT, point_in_rect,
    ui,
};

pub struct Panel {
    pub cell: (i64, i64),
    pub selected: usize,
    pub text: String,
    pub list_scroll: usize,
    pub text_scroll: usize,
    pub text_focused: bool,
}

pub struct Layout {
    pub frame: Rectangle,
    pub list_area: Rectangle,
    pub list_rows: Vec<(Rectangle, usize)>,
    pub text_area: Rectangle,
    pub save_button: Rectangle,
    pub close_button: Rectangle,
    pub visible_lines: usize,
    pub line_height: f32,
    pub text_size: f32,
    pub title: String,
}

impl Panel {
    pub fn new(cell: (i64, i64), selected: usize, text: String) -> Self {
        Self {
            cell,
            selected,
            text,
            list_scroll: 0,
            text_scroll: 0,
            text_focused: true,
        }
    }

    pub fn layout(&self, names: &[String], width: i32, height: i32) -> Layout {
        let scale = ui::scale(width, height);
        let pad = 16.0 * scale;
        let size = 17.0 * scale;
        let row_height = 36.0 * scale;
        let panel_width = (920.0 * scale).min(width as f32 - pad * 2.0).max(1.0);
        let panel_height = (600.0 * scale).min(height as f32 - pad * 2.0).max(1.0);
        let frame = Rectangle::new(
            (width as f32 - panel_width) / 2.0,
            (height as f32 - panel_height) / 2.0,
            panel_width,
            panel_height,
        );
        let list_width = panel_width * 0.36;
        let list_top = frame.y + row_height * 2.3;
        let list_bottom = frame.y + panel_height - row_height - pad * 2.0;
        let list_area = Rectangle::new(
            frame.x + pad,
            list_top,
            list_width - pad,
            (list_bottom - list_top).max(1.0),
        );
        let visible_rows = (list_area.height / row_height).floor() as usize;
        let list_rows = names
            .iter()
            .enumerate()
            .skip(self.list_scroll)
            .take(visible_rows)
            .map(|(index, _)| {
                (
                    Rectangle::new(
                        list_area.x,
                        list_area.y + (index - self.list_scroll) as f32 * row_height,
                        list_area.width,
                        row_height - 3.0 * scale,
                    ),
                    index,
                )
            })
            .collect();
        let text_area = Rectangle::new(
            frame.x + list_width,
            list_top,
            panel_width - list_width - pad,
            list_area.height,
        );
        let button_width = (panel_width - pad * 3.0) / 2.0;
        let button_y = frame.y + panel_height - row_height - pad;
        let save_button = Rectangle::new(frame.x + pad, button_y, button_width, row_height);
        let close_button = Rectangle::new(
            frame.x + pad * 2.0 + button_width,
            button_y,
            button_width,
            row_height,
        );
        let line_height = size + 7.0 * scale;
        let visible_lines = ((text_area.height - pad * 2.0) / line_height).floor() as usize;
        Layout {
            frame,
            list_area,
            list_rows,
            text_area,
            save_button,
            close_button,
            visible_lines,
            line_height,
            text_size: size,
            title: format!(
                "Object descriptions - cell ({}, {})",
                self.cell.0, self.cell.1
            ),
        }
    }
}

impl Layout {
    pub fn draw(
        &self,
        panel: &Panel,
        names: &[String],
        draw: &mut RaylibDrawHandle<'_>,
        mouse: Vector2,
    ) {
        draw.draw_rectangle(
            0,
            0,
            draw.get_screen_width(),
            draw.get_screen_height(),
            Color::new(0, 0, 0, 170),
        );
        draw.draw_rectangle_rec(self.frame, DIALOG_BG);
        draw.draw_rectangle_lines_ex(self.frame, 2.0, DIALOG_BORDER);
        ui::draw_text(
            draw,
            &self.title,
            self.frame.x + 16.0,
            self.frame.y + 12.0,
            self.text_size * 1.15,
            VIEWER_TEXT,
        );
        ui::draw_text(
            draw,
            &ui::fit(
                "Objects in this grid piece",
                self.text_size * 0.85,
                self.text_area.x - self.frame.x - 24.0,
            ),
            self.frame.x + 16.0,
            self.frame.y + self.text_size + 22.0,
            self.text_size * 0.85,
            VIEWER_TEXT,
        );
        ui::draw_text(
            draw,
            &ui::fit(
                "Description (plain text; Enter adds a line, Ctrl+S saves)",
                self.text_size * 0.85,
                self.text_area.width,
            ),
            self.text_area.x,
            self.frame.y + self.text_size + 22.0,
            self.text_size * 0.85,
            VIEWER_TEXT,
        );
        for (rect, index) in &self.list_rows {
            let selected = panel.selected == *index;
            draw.draw_rectangle_rec(*rect, if selected { BUTTON_HOVER_BG } else { BUTTON_BG });
            let label = names
                .get(*index)
                .map(String::as_str)
                .unwrap_or("Missing object");
            ui::draw_text_in(
                draw,
                &ui::fit(label, self.text_size * 0.78, rect.width - 12.0),
                *rect,
                6.0,
                self.text_size * 0.78,
                BUTTON_TEXT,
            );
        }
        draw.draw_rectangle_rec(self.text_area, Color::new(18, 20, 26, 255));
        draw.draw_rectangle_lines_ex(self.text_area, 1.0, DIALOG_BORDER);
        let pad = 10.0;
        let lines = ui::wrap_full(
            &panel.text,
            self.text_size,
            (self.text_area.width - pad * 2.0).max(1.0),
        );
        let max_scroll = lines.len().saturating_sub(self.visible_lines);
        let start = panel.text_scroll.min(max_scroll);
        for (offset, line) in lines
            .iter()
            .skip(start)
            .take(self.visible_lines)
            .enumerate()
        {
            ui::draw_text(
                draw,
                line,
                self.text_area.x + pad,
                self.text_area.y + pad + offset as f32 * self.line_height,
                self.text_size,
                VIEWER_TEXT,
            );
        }
        if panel.text.is_empty() {
            ui::draw_text(
                draw,
                &ui::fit(
                    "Type a description for the selected object...",
                    self.text_size * 0.85,
                    self.text_area.width - pad * 2.0,
                ),
                self.text_area.x + pad,
                self.text_area.y + pad,
                self.text_size * 0.85,
                Color::new(150, 155, 165, 255),
            );
        }
        draw_button(draw, self.save_button, "Save", mouse);
        draw_button(draw, self.close_button, "Save and close", mouse);
    }
}

pub fn point_in_list(mouse: Vector2, rows: &[(Rectangle, usize)]) -> Option<usize> {
    rows.iter()
        .find(|(rect, _)| point_in_rect(mouse, *rect))
        .map(|(_, index)| *index)
}

fn draw_button(draw: &mut RaylibDrawHandle<'_>, rect: Rectangle, label: &str, mouse: Vector2) {
    draw.draw_rectangle_rec(
        rect,
        if point_in_rect(mouse, rect) {
            BUTTON_HOVER_BG
        } else {
            BUTTON_BG
        },
    );
    let size = 17.0 * ui::scale(draw.get_screen_width(), draw.get_screen_height());
    ui::draw_text_centered(draw, label, rect, size, BUTTON_TEXT);
}
