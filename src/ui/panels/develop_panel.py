from pathlib import Path

import logging
import sqlite3

from PyQt6.QtCore import QObject, Qt, QThreadPool, QTimer
from PyQt6.QtGui import QImage, QPixmap
from PyQt6.QtWidgets import (
    QHBoxLayout, QLabel, QPushButton, QScrollArea, QSizePolicy, QSplitter, QVBoxLayout, QWidget, QCheckBox,
)

from src.ui.develop_info import read_exposure_text
from src.ui.develop_sections import (
    DevelopControls, basic_panel, calibration_panel, collections_tree, color_grading_panel,
    color_mixer_panel, crop_panel, detail_panel, effects_panel, history_list, lens_panel, presets_panel,
    tone_curve_panel, transform_panel,
)
from src.catalog.photo_pages import list_catalog_indexes
from src.catalog.marks import read_photo_marks
from src.catalog.removal import photo_id_of_index
from src.develop.crop_settings import CropSettings, decode_crop
from src.develop.history import SAVED_LABEL, DevelopHistory, develop_settings, import_settings
from src.develop.mark_text import marks_text
from src.develop.crop_store import load_crop, save_crop
from src.develop.tone_settings import TONE_KEYS, decode_tone
from src.develop.tone_store import load_tone, save_tone
from src.imaging.lru_cache import LruCache
from src.ui.dialogs.import_dialog import ImageProcessorRunnable
from src.ui.density import Density
from src.ui.panels.base_panel import BasePanel
from src.ui.themes import StyleSheet
from src.ui.crop_binding import CropBinding
from src.ui.white_balance_binding import WhiteBalanceBinding
from src.imaging.basic_tone import BasicTone
from src.imaging.color_grade import ColorGrade
from src.imaging.presence import PresenceSettings
from src.ui.preview_image import clipping_overlay, crop_preview, grade_image, tone_image
from src.ui.widgets.collapsible_section import CollapsibleSection, PanelColumn
from src.ui.widgets.filmstrip_widget import FilmstripWidget
from src.ui.widgets.histogram_widget import HistogramWidget


logger = logging.getLogger(__name__)
SAVE_DELAY_MS = 400
THUMB_CACHE_LIMIT = 400

class ThumbRelay(QObject):
    def __init__(self, panel: "DevelopPanel", session: int) -> None:
        super().__init__()
        self._panel = panel
        self._session = session

    def receive(self, path: str, _name: str, image: QImage) -> None:
        self._panel._on_thumb(path, image, self._session)


class DevelopPanel(BasePanel):
    def __init__(self) -> None:
        self._catalog: Path | None = None
        self._controls = DevelopControls()
        self._baseline: list[int] = []
        self._photos: list[Path] = []
        self._current: Path | None = None
        self._loading = False
        self._histories: dict[int, DevelopHistory] = {}
        self._save_timer = _save_timer()
        self._source_image = QImage()
        self._thumbs: LruCache[Path, QPixmap] = LruCache(THUMB_CACHE_LIMIT)
        self._requested: set[Path] = set()
        self._session = 0
        self._relays: list[ThumbRelay] = []
        self._pool = QThreadPool()
        self._pool.setMaxThreadCount(4)
        super().__init__("develop")

    def _setup_ui(self) -> None:
        self.setStyleSheet(_develop_style())
        root = QVBoxLayout(self)
        root.setContentsMargins(0, 0, 0, 0)
        root.setSpacing(0)
        root.addWidget(self._workspace(), 1)
        root.addWidget(self._build_filmstrip())
        self._load_photos()

    def _workspace(self) -> QSplitter:
        splitter = QSplitter(Qt.Orientation.Horizontal)
        splitter.addWidget(self._left_column())
        splitter.addWidget(self._center_column())
        splitter.addWidget(self._right_column())
        splitter.setSizes([250, 860, 300])
        return splitter

    def _left_column(self) -> PanelColumn:
        column = PanelColumn()
        self.navigator = _navigator_preview("No photo")
        column.add_section(CollapsibleSection("Navigator", self.navigator, arrow_on_left=True))
        column.add_section(CollapsibleSection("Presets", presets_panel(self._controls), arrow_on_left=True, fill=True), 1)
        column.add_section(CollapsibleSection("Snapshots", _note("No snapshots"), expanded=False, arrow_on_left=True))
        self.history_widget = history_list()
        self.history_widget.currentRowChanged.connect(self._on_history_selected)
        column.add_section(CollapsibleSection("History", self.history_widget, arrow_on_left=True))
        column.add_section(CollapsibleSection("Collections", collections_tree(), expanded=False, arrow_on_left=True))
        return column

    def _center_column(self) -> QWidget:
        column = QWidget()
        layout = QVBoxLayout(column)
        layout.setContentsMargins(8, 4, 8, 2)
        layout.setSpacing(2)
        self.filename_label = _info_label(Density.TITLE_PX)
        self.exposure_label = _info_label(Density.HINT_PX)
        self.marks_label = _info_label(Density.BODY_PX)
        self.preview = _empty_preview("Select a photo.")
        layout.addWidget(self.filename_label)
        layout.addWidget(self.exposure_label)
        layout.addWidget(self.marks_label)
        layout.addWidget(self.preview, 1)
        layout.addWidget(self._center_toolbar())
        return column

    def _right_column(self) -> QWidget:
        column = QWidget()
        layout = QVBoxLayout(column)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        layout.addWidget(_scroll(self._tool_stack()), 1)
        layout.addWidget(self._previous_reset())
        return column

    def _tool_stack(self) -> QWidget:
        stack = QWidget()
        stack.setObjectName("toolStack")
        layout = QVBoxLayout(stack)
        layout.setContentsMargins(4, 2, 4, 2)
        layout.setSpacing(2)
        self.histogram = HistogramWidget()
        layout.addWidget(CollapsibleSection("Histogram", self.histogram))
        layout.addWidget(_tool_row())
        self._add_tool_sections(layout)
        layout.addStretch()
        return stack

    def _add_tool_sections(self, layout: QVBoxLayout) -> None:
        sections = (
            ("Crop", crop_panel(self._controls), False),
            ("Basic", basic_panel(self._controls), True),
            ("Tone Curve", tone_curve_panel(self._controls), False),
            ("Color Mixer", color_mixer_panel(self._controls), False),
            ("Color Grading", color_grading_panel(self._controls), False),
            ("Detail", detail_panel(self._controls), False),
            ("Lens Corrections", lens_panel(self._controls), False),
            ("Transform", transform_panel(self._controls), False),
            ("Effects", effects_panel(self._controls), False),
            ("Calibration", calibration_panel(self._controls), False),
        )
        for title, content, expanded in sections:
            layout.addWidget(CollapsibleSection(title, content, expanded=expanded))
        self._bind_preview_sliders()
        self._bind_tone_persistence()
        self._crop = CropBinding(self._controls, self._on_crop_edited)
        self._balance = WhiteBalanceBinding(self._controls, lambda: self._source_image)

    def _center_toolbar(self) -> QWidget:
        bar = QWidget()
        row = QHBoxLayout(bar)
        row.setContentsMargins(0, 0, 0, 0)
        row.setSpacing(4)
        row.addWidget(QPushButton("Copy..."))
        row.addWidget(QPushButton("Paste"))
        self.compare_button = QPushButton("Before/After")
        self.compare_button.setCheckable(True)
        self.compare_button.toggled.connect(self._paint_preview)
        row.addWidget(self.compare_button)
        self.clipping_button = QPushButton("Clipping")
        self.clipping_button.setCheckable(True)
        self.clipping_button.toggled.connect(self._paint_preview)
        row.addWidget(self.clipping_button)
        row.addStretch()
        proofing = QCheckBox("Soft Proofing")
        row.addWidget(proofing)
        return bar

    def _previous_reset(self) -> QWidget:
        bar = QWidget()
        bar.setObjectName("panelActionBar")
        bar.setAttribute(Qt.WidgetAttribute.WA_StyledBackground, True)
        row = QHBoxLayout(bar)
        row.setContentsMargins(4, 4, 4, 4)
        row.setSpacing(4)
        previous = _action_button("Previous", self._restore_previous)
        reset = _action_button("Reset", self._reset_controls)
        row.addWidget(previous, 1)
        row.addWidget(reset, 1)
        return bar

    def _build_filmstrip(self) -> FilmstripWidget:
        self.filmstrip = FilmstripWidget()
        self.filmstrip.photo_selected.connect(self._on_filmstrip)
        self.filmstrip.thumbnails_needed.connect(self._request_thumbs)
        return self.filmstrip

    def _bind_preview_sliders(self) -> None:
        for row in self._controls.first_named(TONE_KEYS):
            row.changed.connect(self._paint_preview)

    def _bind_tone_persistence(self) -> None:
        self._save_timer.timeout.connect(self._save_tone)
        for row in self._controls.first_named(TONE_KEYS):
            row.changed.connect(self._schedule_save)

    def _on_crop_edited(self) -> None:
        self._paint_preview()
        self._schedule_save()

    def _schedule_save(self) -> None:
        if not self._loading:
            self.compare_button.setChecked(False)
            self._save_timer.start(SAVE_DELAY_MS)

    def _save_tone(self) -> None:
        self._save_timer.stop()
        photo_id = self._current_photo_id()
        if photo_id is None or self._catalog is None:
            return
        if self._persist(photo_id):
            self._record_history(photo_id)

    def _persist(self, photo_id: int) -> bool:
        try:
            self._write_settings(photo_id)
        except sqlite3.Error as error:
            logger.error("Could not save Develop Settings for photo %s: %s", photo_id, error)
            return False
        return True

    def _write_settings(self, photo_id: int) -> None:
        save_tone(self._catalog, photo_id, self._controls.named_values(TONE_KEYS))
        save_crop(self._catalog, photo_id, self._crop.read())

    def _current_settings(self) -> dict[str, str]:
        return develop_settings(self._controls.named_values(TONE_KEYS), self._crop.read())

    def _history_for(self, photo_id: int) -> DevelopHistory:
        if photo_id not in self._histories:
            history = DevelopHistory(import_settings())
            history.record(self._current_settings(), SAVED_LABEL)
            self._histories[photo_id] = history
        return self._histories[photo_id]

    def _record_history(self, photo_id: int) -> None:
        if self._history_for(photo_id).record(self._current_settings()):
            self._show_history(photo_id)

    def _show_history(self, photo_id: int) -> None:
        history = self._history_for(photo_id)
        self.history_widget.blockSignals(True)
        self.history_widget.clear()
        self.history_widget.addItems([step.label for step in history.steps])
        self.history_widget.setCurrentRow(history.current_index)
        self.history_widget.blockSignals(False)

    def _on_history_selected(self, row: int) -> None:
        photo_id = self._current_photo_id()
        if row < 0 or photo_id is None or self._catalog is None:
            return
        self._flush_tone()
        self._apply_settings(self._history_for(photo_id).select(row))
        self._persist(photo_id)
        self._paint_preview()

    def _apply_settings(self, settings: dict[str, str]) -> None:
        self._loading = True
        self._controls.restore_named(TONE_KEYS, decode_tone(settings))
        self._crop.write(decode_crop(settings))
        self._balance.show_choice()
        self._loading = False

    def _current_photo_id(self) -> int | None:
        if self._current is None:
            return None
        return photo_id_of_index(self._current)

    def _load_tone(self, path: Path) -> None:
        photo_id = photo_id_of_index(path)
        known = photo_id is not None and self._catalog is not None
        stored = load_tone(self._catalog, photo_id) if known else {}
        self._loading = True
        self._controls.restore_named(TONE_KEYS, stored)
        self._crop.write(load_crop(self._catalog, photo_id) if known else CropSettings())
        self._balance.show_choice()
        self._loading = False

    def show_catalog(self, catalog: Path | None) -> None:
        self._flush_tone()
        self._catalog = catalog
        self._load_photos()

    def _load_photos(self) -> None:
        self._cancel_load()
        self._show_paths(self._catalog_indexes())

    def _catalog_indexes(self) -> list[Path]:
        if self._catalog is None:
            return []
        return list_catalog_indexes(self._catalog)

    def _show_paths(self, paths: list[Path]) -> None:
        self._photos = list(paths)
        self._reset_thumbs()
        self.filmstrip.set_photos(self._photos)
        photo = _first_visible(self._photos)
        if photo is not None:
            self.filmstrip.select_photo(photo)
        self.filmstrip.request_nearby_thumbnails()

    def _reset_thumbs(self) -> None:
        self._session += 1
        self._relays.clear()
        self._thumbs.clear()
        self._requested.clear()

    def _request_thumbs(self, paths: list) -> None:
        for path in paths:
            if path not in self._requested:
                self._requested.add(path)
                self._queue_thumb(path, self._session)

    def _queue_thumb(self, path: Path, session: int) -> None:
        relay = ThumbRelay(self, session)
        runnable = ImageProcessorRunnable([str(path)], len(self._relays), 360)
        runnable.signals.image_found.connect(relay.receive)
        self._relays.append(relay)
        self._pool.start(runnable)

    def _on_thumb(self, path: str, image: QImage, session: int) -> None:
        if session != self._session or image.isNull():
            return
        photo = Path(path)
        self._cache_thumb(photo, QPixmap.fromImage(image))
        if self._current == photo:
            self._set_source(image)

    def _cache_thumb(self, photo: Path, pixmap: QPixmap) -> None:
        for evicted in self._thumbs.put(photo, pixmap):
            self._requested.discard(evicted)
            self.filmstrip.clear_thumbnail(evicted)
        self.filmstrip.set_thumbnail(photo, pixmap)

    def _on_filmstrip(self, path: str) -> None:
        self._show_photo(Path(path))

    def _show_marks(self) -> None:
        photo_id = self._current_photo_id()
        if photo_id is None or self._catalog is None:
            self.marks_label.setText("")
            return
        self.marks_label.setText(marks_text(read_photo_marks(self._catalog, photo_id)))

    def showEvent(self, event) -> None:
        super().showEvent(event)
        self._show_marks()

    def _flush_tone(self) -> None:
        if self._save_timer.isActive():
            self._save_tone()

    def hideEvent(self, event) -> None:
        self._flush_tone()
        super().hideEvent(event)

    def _show_photo(self, path: Path) -> None:
        self._flush_tone()
        self._current = path
        self._load_tone(path)
        self._show_marks()
        self.filename_label.setText(path.name)
        self.exposure_label.setText(read_exposure_text(path))
        image = QImage(str(path))
        self._set_source(image)
        self._baseline = self._controls.values()
        self._show_current_history()

    def _show_current_history(self) -> None:
        photo_id = self._current_photo_id()
        if photo_id is not None:
            self._show_history(photo_id)

    def _set_source(self, image: QImage) -> None:
        self._source_image = image
        self.preview.setVisible(True)
        self._paint_preview()

    def _paint_preview(self) -> None:
        image = self._source_image if self.compare_button.isChecked() else self._edited_image()
        self.histogram.set_image(image)
        _show_pixmap(self.navigator, image, self.navigator.contentsRect().size())
        _show_pixmap(self.preview, self._with_clipping(image), self.preview.contentsRect().size())

    def _with_clipping(self, image: QImage) -> QImage:
        return clipping_overlay(image) if self.clipping_button.isChecked() else image

    def _edited_image(self) -> QImage:
        cropped = crop_preview(self._source_image, self._crop.read())
        tone = self._controls.named_values(TONE_KEYS)
        toned = tone_image(cropped, tone.get("Exposure", 0), tone.get("Contrast", 0))
        return grade_image(
            toned,
            ColorGrade.from_tone(tone),
            PresenceSettings.from_tone(tone),
            BasicTone.from_tone(tone),
        )

    def _reset_controls(self) -> None:
        self._controls.reset()
        self._balance.show_choice()
        self._paint_preview()

    def _restore_previous(self) -> None:
        self._controls.restore(self._baseline)
        self._balance.show_choice()
        self._paint_preview()

    def _cancel_load(self) -> None:
        self._session += 1
        self._relays.clear()
        self._pool.clear()

    def resizeEvent(self, event) -> None:
        super().resizeEvent(event)
        if hasattr(self, "preview"):
            self._paint_preview()


def _save_timer() -> QTimer:
    timer = QTimer()
    timer.setSingleShot(True)
    return timer


def _empty_preview(text: str) -> QLabel:
    label = QLabel(text)
    label.setAlignment(Qt.AlignmentFlag.AlignCenter)
    label.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Ignored)
    label.setStyleSheet("background-color: rgb(51, 51, 51); color: rgb(184, 184, 184);")
    return label


def _navigator_preview(text: str) -> QLabel:
    label = QLabel(text)
    label.setAlignment(Qt.AlignmentFlag.AlignCenter)
    label.setFixedHeight(140)
    label.setMinimumWidth(0)
    label.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
    label.setStyleSheet(
        "background-color: rgb(60, 60, 60); color: rgb(180, 180, 180);"
        " border: 1px solid rgb(24, 24, 24); margin: 6px;"
    )
    return label


def _action_button(title: str, handler) -> QPushButton:
    button = QPushButton(title)
    button.setObjectName("panelActionButton")
    button.clicked.connect(handler)
    return button


def _info_label(size: int) -> QLabel:
    label = QLabel("")
    label.setWordWrap(False)
    label.setStyleSheet(f"color: rgb(230, 230, 230); font-size: {size}px; background: transparent;")
    return label


def _first_visible(paths: list[Path]) -> Path | None:
    raw_suffixes = {".arw", ".cr2", ".cr3", ".nef", ".raf", ".orf", ".rw2", ".dng"}
    for path in paths:
        if path.suffix.lower() not in raw_suffixes:
            return path
    if paths:
        return paths[0]
    return None


def _tool_row() -> QWidget:
    row = QWidget()
    row.setObjectName("toolStrip")
    row.setAttribute(Qt.WidgetAttribute.WA_StyledBackground, True)
    layout = QHBoxLayout(row)
    layout.setContentsMargins(4, 2, 4, 2)
    layout.setSpacing(2)
    for title in ("Crop", "Spot", "Red Eye", "Mask"):
        button = QPushButton(title)
        button.setMinimumWidth(0)
        layout.addWidget(button, 1)
    return row


def _scroll(widget: QWidget) -> QScrollArea:
    area = QScrollArea()
    area.setWidgetResizable(True)
    area.setFrameShape(QScrollArea.Shape.NoFrame)
    area.setWidget(widget)
    return area


def _show_pixmap(label: QLabel, image: QImage, size) -> None:
    if image.isNull() or size.width() < 2 or size.height() < 2:
        label.setText("The file is offline or missing.")
        return
    pixmap = QPixmap.fromImage(image)
    label.setPixmap(pixmap.scaled(size, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.SmoothTransformation))


def _note(text: str) -> QLabel:
    label = QLabel(text)
    label.setContentsMargins(8, 6, 8, 6)
    return label


def _develop_style() -> str:
    return StyleSheet.LIGHTROOM
