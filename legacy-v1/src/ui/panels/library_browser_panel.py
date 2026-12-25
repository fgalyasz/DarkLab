import logging
import sqlite3
from datetime import datetime
from pathlib import Path

from PyQt6.QtCore import QEvent, QObject, Qt, QThreadPool, QTimer, pyqtSignal
from PyQt6.QtGui import QImage, QKeySequence, QPixmap, QShortcut
from PyQt6.QtWidgets import (
    QComboBox, QDialog, QFileDialog, QFormLayout, QHBoxLayout, QLabel, QLineEdit,
    QListWidget, QMessageBox, QPushButton, QScrollArea, QSizePolicy, QSlider, QSplitter,
    QStackedWidget, QTextEdit, QVBoxLayout, QWidget,
)

from src.config.config_manager import ConfigManager
from src.catalog.catalog_folders import catalog_folders, folder_photo_ids, relink_folder
from src.catalog.index_images import IndexPaths
from src.catalog.library_query import MarkFilter, query_photo_ids
from src.catalog.marks import read_marked, write_mark
from src.catalog.library_query import CAPTURE, IMPORTED, NAME, RATING
from src.catalog.missing import RelinkError, missing_photo_ids
from src.catalog.removal import photo_id_of_index, remove_indexes
from src.exporting.batch import export_photos
from src.imaging.lru_cache import LruCache
from src.exporting.messages import report_summary
from src.ui.dialogs.export_dialog import ExportDialog
from src.ui.dialogs.removal_choice_dialog import RemovalChoiceDialog
from src.ui.dialogs.import_dialog import ImageDiscoveryThread, ImageProcessorRunnable
from src.ui.import_summary import byte_total, format_byte_count
from src.ui.library_catalog import filter_paths, keyword_tokens
from src.ui.density import Density
from src.ui.panels.base_panel import BasePanel
from src.ui.themes import StyleSheet
from src.ui.preview_image import tone_image
from src.ui.widgets.catalog_folder_panel import CatalogFolderPanel
from src.ui.widgets.collapsible_section import CollapsibleSection, PanelColumn
from src.ui.widgets.filmstrip_widget import FilmstripWidget
from src.ui.widgets.grid_image_widget import GridImageWidget
from src.ui.widgets.histogram_widget import HistogramWidget
from src.ui.widgets.slider_row import DevelopSlider


logger = logging.getLogger(__name__)

THUMB_CACHE_LIMIT = 400

PICK_CHOICES = (
    ("Flag: Any", "any"),
    ("Picked", "accepted"),
    ("Rejected", "rejected"),
    ("Unflagged", "none"),
)
COLOR_CHOICES = (
    ("Color: Any", "any"),
    ("No color", "none"),
    ("Red", "red"),
    ("Orange", "orange"),
    ("Yellow", "yellow"),
    ("Green", "green"),
    ("Blue", "blue"),
    ("Purple", "purple"),
)


class ThumbRelay(QObject):
    def __init__(self, panel: "LibraryBrowserPanel", session: int) -> None:
        super().__init__()
        self._panel = panel
        self._session = session

    def receive(self, path: str, _name: str, image: QImage) -> None:
        self._panel._on_thumb(path, image, self._session)
        self._panel._release_relay(self)


class LibraryBrowserPanel(BasePanel):
    import_requested = pyqtSignal()
    catalog_changed = pyqtSignal()

    def __init__(self) -> None:
        self._config = ConfigManager()
        self._catalog: Path | None = None
        self._paths: IndexPaths | None = None
        self._scope: frozenset[int] | None = None
        self._missing: set[Path] = set()
        self._checked: set[Path] = set()
        self._folder: Path | None = None
        self._selected: list[Path] = []
        self._thumbs: LruCache[Path, QPixmap] = LruCache(THUMB_CACHE_LIMIT)
        self._requested: set[Path] = set()
        self._keywords: dict[str, str] = {}
        self._comments: dict[str, str] = {}
        self._active_path = ""
        self._navigator_image = QImage()
        self._exposure = 0
        self._contrast = 0
        self._view = "grid"
        self._session = 0
        self._syncing = False
        self._notes_locked = False
        self._discovery: ImageDiscoveryThread | None = None
        self._relays: list[ThumbRelay] = []
        self._pool = QThreadPool()
        self._pool.setMaxThreadCount(4)
        super().__init__("library")

    def _setup_ui(self) -> None:
        self.setStyleSheet(_library_style())
        root = QVBoxLayout(self)
        root.setContentsMargins(0, 0, 0, 0)
        root.setSpacing(0)
        root.addWidget(self._workspace(), 1)
        root.addWidget(self._build_filmstrip())
        root.addWidget(self._build_toolbar())
        self._finish_library()

    def _workspace(self) -> QSplitter:
        splitter = QSplitter(Qt.Orientation.Horizontal)
        splitter.addWidget(self._left_column())
        splitter.addWidget(self._center_column())
        splitter.addWidget(self._right_column())
        splitter.setSizes([250, 860, 280])
        return splitter

    def _left_column(self) -> PanelColumn:
        column = PanelColumn()
        self.navigator = self._navigator_label()
        self.catalog = self._catalog_list()
        self.folders = CatalogFolderPanel()
        self.folders.folder_chosen.connect(self._load_folder)
        self.folders.relink_requested.connect(self._relink_folder)
        self.collections = self._static_list(["Quick Collection"])
        self.publish = self._static_list(["Hard Drive", "Flickr"])
        column.add_section(CollapsibleSection("Navigator", self.navigator, arrow_on_left=True))
        column.add_section(CollapsibleSection("Catalog", self.catalog, arrow_on_left=True))
        column.add_section(CollapsibleSection("Folders", self.folders, arrow_on_left=True, fill=True), 1)
        column.add_section(CollapsibleSection("Collections", self.collections, arrow_on_left=True))
        column.add_section(CollapsibleSection("Publish Services", self.publish, arrow_on_left=True))
        return column

    def _center_column(self) -> QWidget:
        column = QWidget()
        layout = QVBoxLayout(column)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        layout.addWidget(self._filter_bar())
        layout.addWidget(self._center_stack(), 1)
        return column

    def _right_column(self) -> PanelColumn:
        column = PanelColumn()
        self.histogram = HistogramWidget()
        column.add_section(CollapsibleSection("Histogram", self.histogram))
        column.add_section(CollapsibleSection("Quick Develop", self._quick_develop()))
        column.add_section(CollapsibleSection("Keywording", self._keyword_editor()))
        column.add_section(CollapsibleSection("Keyword List", self._keyword_list(), fill=True), 1)
        column.add_section(CollapsibleSection("Metadata", self._metadata_form()))
        column.add_section(CollapsibleSection("Comments", self._comments_editor()))
        return column

    def _navigator_label(self) -> QLabel:
        label = QLabel("No photo selected")
        label.setAlignment(Qt.AlignmentFlag.AlignCenter)
        label.setFixedHeight(150)
        label.setMinimumWidth(0)
        label.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        label.setStyleSheet(
            "background-color: rgb(60, 60, 60); color: rgb(180, 180, 180);"
            " border: 1px solid rgb(24, 24, 24); margin: 6px;"
        )
        return label

    def _catalog_list(self) -> QListWidget:
        catalog = QListWidget()
        catalog.addItem("All Photographs")
        catalog.addItem("Previous Import")
        catalog.setFixedHeight(72)
        catalog.currentRowChanged.connect(self._on_catalog)
        return catalog

    def _static_list(self, names: list[str]) -> QListWidget:
        widget = QListWidget()
        for name in names:
            widget.addItem(name)
        widget.setFixedHeight(28 * max(1, len(names)) + 8)
        return widget

    def _filter_bar(self) -> QWidget:
        bar = QWidget()
        bar.setFixedHeight(Density.FILTER_BAR_HEIGHT)
        row = QHBoxLayout(bar)
        row.setContentsMargins(6, 2, 6, 2)
        row.setSpacing(4)
        filter_label = QLabel("Filter")
        filter_label.setStyleSheet(f"font-size: {Density.BODY_PX}px;")
        row.addWidget(filter_label)
        self.filter_edit = QLineEdit()
        self.filter_edit.setPlaceholderText("Filename")
        self.filter_edit.textChanged.connect(self._refresh_grid)
        self.rating_combo = self._rating_combo()
        self.pick_combo = self._pick_combo()
        self.color_combo = self._color_combo()
        row.addWidget(self.filter_edit, 1)
        row.addWidget(self.rating_combo)
        row.addWidget(self.pick_combo)
        row.addWidget(self.color_combo)
        row.addWidget(self._clear_filter_button())
        return bar

    def _pick_combo(self) -> QComboBox:
        combo = QComboBox()
        for label, value in PICK_CHOICES:
            combo.addItem(label, value)
        combo.currentIndexChanged.connect(self._refresh_grid)
        return combo

    def _color_combo(self) -> QComboBox:
        combo = QComboBox()
        for label, value in COLOR_CHOICES:
            combo.addItem(label, value)
        combo.currentIndexChanged.connect(self._refresh_grid)
        return combo

    def _clear_filter_button(self) -> QPushButton:
        button = QPushButton("Clear")
        button.clicked.connect(self._clear_filter)
        return button

    def _clear_filter(self) -> None:
        for combo in (self.rating_combo, self.pick_combo, self.color_combo):
            combo.blockSignals(True)
            combo.setCurrentIndex(0)
            combo.blockSignals(False)
        self.filter_edit.setText("")
        self._refresh_grid()

    def _rating_combo(self) -> QComboBox:
        combo = QComboBox()
        combo.addItem("Rating: Any", "any")
        for stars in range(1, 6):
            combo.addItem(f"{stars}+ stars", str(stars))
        combo.currentIndexChanged.connect(self._refresh_grid)
        return combo

    def _center_stack(self) -> QStackedWidget:
        self.center_stack = QStackedWidget()
        self.grid_scroll = _scroll(self._build_grid())
        self.loupe = QLabel("Select a photo.")
        self.loupe.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.loupe.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Ignored)
        self.center_stack.addWidget(self.grid_scroll)
        self.center_stack.addWidget(self.loupe)
        return self.center_stack

    def _build_grid(self) -> GridImageWidget:
        self.grid = GridImageWidget()
        self.grid.selection_changed.connect(self._on_grid_selection)
        self.grid.thumbnails_needed.connect(self._request_thumbs)
        self.grid.paths_visible.connect(self._check_missing)
        self.grid.marker_changed.connect(self._on_marker_changed)
        return self.grid

    def _quick_develop(self) -> QWidget:
        panel = QWidget()
        panel.setObjectName("panelBody")
        form = QFormLayout(panel)
        form.setContentsMargins(8, 6, 8, 6)
        form.setHorizontalSpacing(8)
        form.setVerticalSpacing(2)
        self.exposure_slider = self._tone_slider()
        self.contrast_slider = self._tone_slider()
        reset = QPushButton("Reset")
        reset.clicked.connect(self._reset_tone)
        form.addRow("Exposure", self.exposure_slider)
        form.addRow("Contrast", self.contrast_slider)
        form.addRow("", reset)
        return panel

    def _tone_slider(self) -> QSlider:
        slider = DevelopSlider()
        slider.setRange(-100, 100)
        slider.setValue(0)
        slider.valueChanged.connect(self._apply_tone)
        return slider

    def _keyword_editor(self) -> QTextEdit:
        self.keywords_edit = QTextEdit()
        self.keywords_edit.setFixedHeight(56)
        self.keywords_edit.setPlaceholderText("Keywords, one per line")
        self.keywords_edit.textChanged.connect(self._on_keywords_changed)
        return self.keywords_edit

    def _keyword_list(self) -> QListWidget:
        self.keyword_list = QListWidget()
        self.keyword_list.setFixedHeight(72)
        return self.keyword_list

    def _metadata_form(self) -> QWidget:
        panel = QWidget()
        panel.setObjectName("panelBody")
        form = QFormLayout(panel)
        form.setContentsMargins(8, 6, 8, 6)
        form.setHorizontalSpacing(8)
        form.setVerticalSpacing(2)
        form.setLabelAlignment(Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignVCenter)
        self.meta_name = _meta_value()
        self.meta_folder = _meta_value()
        self.meta_dimensions = _meta_value()
        self.meta_size = _meta_value()
        self.meta_modified = _meta_value()
        form.addRow("File Name", self.meta_name)
        form.addRow("Folder", self.meta_folder)
        form.addRow("Dimensions", self.meta_dimensions)
        form.addRow("Size", self.meta_size)
        form.addRow("Modified", self.meta_modified)
        return panel

    def _comments_editor(self) -> QTextEdit:
        self.comments_edit = QTextEdit()
        self.comments_edit.setFixedHeight(56)
        self.comments_edit.textChanged.connect(self._remember_notes)
        return self.comments_edit

    def _build_filmstrip(self) -> FilmstripWidget:
        self.filmstrip = FilmstripWidget()
        self.filmstrip.photo_selected.connect(self._on_filmstrip)
        return self.filmstrip

    def _build_toolbar(self) -> QWidget:
        bar = QWidget()
        bar.setFixedHeight(Density.TOOL_BAR_HEIGHT)
        row = QHBoxLayout(bar)
        row.setContentsMargins(6, 2, 6, 2)
        row.setSpacing(4)
        self.status_label = QLabel("0 photos")
        row.addWidget(self.status_label)
        row.addWidget(self._tool_button("Import...", self._request_import))
        self.remove_button = self._tool_button("Remove...", self._ask_removal)
        self.remove_button.setEnabled(False)
        row.addWidget(self.remove_button)
        row.addWidget(self._tool_button("Export...", self._export_selected))
        self.grid_button = self._view_button("Grid", "grid")
        self.loupe_button = self._view_button("Loupe", "loupe")
        self.grid_button.setChecked(True)
        row.addWidget(self.grid_button)
        row.addWidget(self.loupe_button)
        row.addStretch()
        row.addWidget(QLabel("Sort"))
        self.sort_combo = self._sort_combo()
        self.thumb_slider = self._thumb_slider()
        row.addWidget(self.sort_combo)
        row.addWidget(QLabel("Thumbnails"))
        row.addWidget(self.thumb_slider)
        return bar

    def _tool_button(self, title: str, handler) -> QPushButton:
        button = QPushButton(title)
        button.clicked.connect(handler)
        return button

    def _view_button(self, title: str, view: str) -> QPushButton:
        button = QPushButton(title)
        button.setCheckable(True)
        button.setProperty("view", view)
        button.clicked.connect(self._on_view_clicked)
        return button

    def _sort_combo(self) -> QComboBox:
        combo = QComboBox()
        combo.addItem("Capture Time", CAPTURE)
        combo.addItem("File Name", NAME)
        combo.addItem("Import Time", IMPORTED)
        combo.addItem("Rating", RATING)
        combo.currentIndexChanged.connect(self._refresh_grid)
        return combo

    def _thumb_slider(self) -> QSlider:
        slider = QSlider(Qt.Orientation.Horizontal)
        slider.setRange(2, 10)
        slider.setValue(6)
        slider.setFixedWidth(120)
        slider.valueChanged.connect(self._apply_grid)
        return slider

    def _on_catalog(self, row: int) -> None:
        if row == 0:
            self._folder = None
            self.folders.clear_selection()
            self._load_all_photographs()
        if row == 1:
            self._load_previous_import()

    def show_catalog(self, catalog: Path | None) -> None:
        self._catalog = catalog
        self._folder = None
        self._load_all_photographs()

    def _catalog_markers(self) -> dict[Path, dict[str, str]]:
        if self._catalog is None or self._paths is None:
            return {}
        return {self._paths.of(photo_id): marks for photo_id, marks in read_marked(self._catalog).items()}

    def _load_markers(self) -> None:
        if hasattr(self, "grid"):
            self.grid.set_image_markers(self._catalog_markers())

    def _on_marker_changed(self, path: Path, kind: str, value: str) -> None:
        photo_id = photo_id_of_index(Path(path))
        if self._catalog is None or photo_id is None:
            return
        try:
            write_mark(self._catalog, photo_id, kind, value)
        except (sqlite3.Error, ValueError) as error:
            logger.error("Could not save %s=%s for photo %s: %s", kind, value, photo_id, error)

    def _load_all_photographs(self) -> None:
        self._cancel_load()
        self._refresh_folders()
        self._show_scope()

    def _refresh_folders(self) -> None:
        folders = [] if self._catalog is None else catalog_folders(self._catalog)
        if self._folder not in {folder.path for folder in folders}:
            self._folder = None
        self.folders.set_folders(folders, self._folder)

    def _folder_scope(self) -> frozenset[int] | None:
        if self._catalog is None or self._folder is None:
            return None
        return frozenset(folder_photo_ids(self._catalog, self._folder))

    def _check_missing(self, paths: list) -> None:
        if self._catalog is None:
            return
        fresh = [Path(path) for path in paths if Path(path) not in self._checked]
        if not fresh:
            return
        self._checked.update(fresh)
        ids = [photo_id for photo_id in map(photo_id_of_index, fresh) if photo_id is not None]
        gone = missing_photo_ids(self._catalog, ids)
        if gone:
            self._missing.update(path for path in fresh if photo_id_of_index(path) in gone)
            self.grid.set_missing_images(self._missing)

    def _load_previous_import(self) -> None:
        self._load_all_photographs()

    def _load_folder(self, folder: Path) -> None:
        self._folder = folder
        self._load_all_photographs()

    def _relink_folder(self, folder: Path) -> None:
        replacement = QFileDialog.getExistingDirectory(self, f"Relink {folder.name}")
        if replacement:
            self.relink_folder_to(folder, Path(replacement))

    def relink_folder_to(self, folder: Path, replacement: Path) -> bool:
        if self._catalog is None:
            return False
        try:
            relink_folder(self._catalog, folder, replacement)
        except (RelinkError, OSError, sqlite3.Error) as error:
            logger.error("Could not relink folder %s to %s: %s", folder, replacement, error)
            QMessageBox.warning(self, "Relink Folder", str(error))
            return False
        self._folder = replacement
        self._load_all_photographs()
        return True

    def _show_scope(self) -> None:
        self._paths = None if self._catalog is None else IndexPaths(self._catalog)
        self._scope = self._folder_scope()
        self._load_markers()
        self._selected = []
        self._clear_selection_panels()
        self._refresh_grid()
        self._start_thumbs()

    def _refresh_grid(self) -> None:
        if not hasattr(self, "grid"):
            return
        visible = self._visible_images()
        self._missing.clear()
        self._checked.clear()
        self.grid.set_images(visible)
        self.grid.set_missing_images(set())
        self.filmstrip.set_photos(visible)
        self._restore_thumbs(visible)
        self._apply_grid()
        self._update_status()

    def _visible_images(self) -> list[Path]:
        if self._catalog is None or self._paths is None:
            return []
        ids = query_photo_ids(self._catalog, self._mark_filter(), str(self.sort_combo.currentData()), self._scope)
        return filter_paths([self._paths.of(photo_id) for photo_id in ids], self.filter_edit.text())

    def _mark_filter(self) -> MarkFilter:
        return MarkFilter(
            str(self.rating_combo.currentData()),
            str(self.pick_combo.currentData()),
            str(self.color_combo.currentData()),
        )

    def _restore_thumbs(self, paths: list[Path]) -> None:
        shown = set(paths)
        for path in self._thumbs.keys():
            if path in shown:
                self._show_thumb(path, self._thumbs.get(path))

    def _show_thumb(self, path: Path, pixmap: QPixmap | None) -> None:
        if pixmap is None:
            return
        self.grid.set_thumbnail(path, pixmap)
        self.filmstrip.set_thumbnail(path, pixmap)

    def _start_thumbs(self) -> None:
        self._session += 1
        self._relays.clear()
        self._requested = set(self._thumbs.keys())
        self.grid.request_visible_thumbnails()

    def _request_thumbs(self, paths: list) -> None:
        for path in paths:
            if path not in self._requested:
                self._requested.add(path)
                self._queue_thumb(path, self._session)

    def _queue_thumb(self, path: Path, session: int) -> None:
        relay = ThumbRelay(self, session)
        runnable = ImageProcessorRunnable([str(path)], len(self._relays), 280)
        runnable.signals.image_found.connect(relay.receive)
        self._relays.append(relay)
        self._pool.start(runnable)

    def _release_relay(self, relay: ThumbRelay) -> None:
        if relay in self._relays:
            self._relays.remove(relay)

    def _on_thumb(self, path: str, image: QImage, session: int) -> None:
        if session != self._session or image.isNull():
            return
        photo = Path(path)
        self._cache_thumb(photo, QPixmap.fromImage(image))
        if self._selected and self._selected[-1] == photo:
            self._set_navigator(image)

    def _cache_thumb(self, photo: Path, pixmap: QPixmap) -> None:
        for evicted in self._thumbs.put(photo, pixmap):
            self._forget_thumb(evicted)
        self._show_thumb(photo, pixmap)

    def _forget_thumb(self, path: Path) -> None:
        self._requested.discard(path)
        self.grid.remove_thumbnail(path)
        self.filmstrip.clear_thumbnail(path)

    def _cancel_load(self) -> None:
        self._session += 1
        self._relays.clear()
        if self._discovery and self._discovery.isRunning():
            self._discovery.cancel()
            self._discovery.wait(300)
        self._pool.clear()

    def _on_grid_selection(self, paths: list) -> None:
        self._remember_notes()
        self._selected = [Path(path) for path in paths]
        self._sync_filmstrip()
        self._show_selection()
        self._update_status()

    def _on_filmstrip(self, path: str) -> None:
        if self._syncing:
            return
        photo = Path(path)
        self.grid.set_selected_images([photo])
        self._on_grid_selection([photo])

    def _sync_filmstrip(self) -> None:
        if not self._selected:
            return
        self._syncing = True
        self.filmstrip.select_photo(self._selected[-1])
        self._syncing = False

    def _show_selection(self) -> None:
        if not self._selected:
            self._clear_selection_panels()
            return
        path = self._selected[-1]
        self._active_path = str(path)
        self._load_notes(self._active_path)
        self._fill_metadata(path)
        self._set_navigator(self._image_for(path))

    def _clear_selection_panels(self) -> None:
        self._active_path = ""
        self._navigator_image = QImage()
        self._paint_previews()
        self._clear_file_fields()
        self._load_notes("")

    def _clear_file_fields(self) -> None:
        _set_meta(self.meta_name, "-")
        _set_meta(self.meta_folder, "-")
        _set_meta(self.meta_size, "-")
        _set_meta(self.meta_modified, "-")

    def _image_for(self, path: Path) -> QImage:
        pixmap = self._thumbs.get(path)
        if pixmap is None:
            return QImage()
        return pixmap.toImage()

    def _set_navigator(self, image: QImage) -> None:
        self._navigator_image = image
        self._paint_previews()
        if self._selected:
            _set_meta(self.meta_dimensions, f"{image.width()} x {image.height()}")

    def _apply_tone(self) -> None:
        self._exposure = self.exposure_slider.value()
        self._contrast = self.contrast_slider.value()
        self._paint_previews()

    def _reset_tone(self) -> None:
        self.exposure_slider.setValue(0)
        self.contrast_slider.setValue(0)

    def _paint_previews(self) -> None:
        image = tone_image(self._navigator_image, self._exposure, self._contrast)
        _show_pixmap(self.navigator, image, self.navigator.contentsRect().size())
        self.histogram.set_image(image)
        if self._view == "loupe":
            _show_pixmap(self.loupe, image, self.loupe.contentsRect().size())

    def _fill_metadata(self, path: Path) -> None:
        _set_meta(self.meta_name, path.name)
        _set_meta(self.meta_folder, str(path.parent))
        _set_meta(self.meta_size, format_byte_count(byte_total([path])))
        _set_meta(self.meta_modified, _modified_text(path))

    def _load_notes(self, path: str) -> None:
        self._notes_locked = True
        self.keywords_edit.setPlainText(self._keywords.get(path, ""))
        self.comments_edit.setPlainText(self._comments.get(path, ""))
        self._fill_keyword_list(self.keywords_edit.toPlainText())
        self._notes_locked = False

    def _remember_notes(self) -> None:
        if self._notes_locked or not self._active_path:
            return
        self._keywords[self._active_path] = self.keywords_edit.toPlainText()
        self._comments[self._active_path] = self.comments_edit.toPlainText()

    def _on_keywords_changed(self) -> None:
        self._remember_notes()
        if not self._notes_locked:
            self._fill_keyword_list(self.keywords_edit.toPlainText())

    def _fill_keyword_list(self, text: str) -> None:
        self.keyword_list.clear()
        for token in keyword_tokens(text):
            self.keyword_list.addItem(token)

    def _on_view_clicked(self) -> None:
        button = self.sender()
        if isinstance(button, QPushButton):
            self._show_view(str(button.property("view")))

    def _show_view(self, view: str) -> None:
        self._view = view
        self.center_stack.setCurrentIndex(0 if view == "grid" else 1)
        self.grid_button.setChecked(view == "grid")
        self.loupe_button.setChecked(view == "loupe")
        self._paint_previews()

    def _finish_library(self) -> None:
        self._bind_removal_keys()
        self._load_all_photographs()
        self.grid_scroll.viewport().installEventFilter(self)

    def eventFilter(self, watched: QObject, event: QEvent) -> bool:
        if self._viewport_resized(watched, event):
            QTimer.singleShot(0, self._apply_grid)
        return super().eventFilter(watched, event)

    def _viewport_resized(self, watched: QObject, event: QEvent) -> bool:
        scroll = getattr(self, "grid_scroll", None)
        if scroll is None:
            return False
        return watched is scroll.viewport() and event.type() == QEvent.Type.Resize

    def _apply_grid(self) -> None:
        if not hasattr(self, "thumb_slider"):
            return
        columns, cell = thumb_cell(self.thumb_slider.value(), self.grid_scroll.viewport().width())
        self._fit_grid(columns, cell)

    def _fit_grid(self, columns: int, cell: int) -> None:
        if self.grid.columns == columns and self.grid.cell_width == cell:
            return
        self.grid.set_grid_layout(columns, cell, int(cell * 1.08) + 42, 8, 0, 0)

    def _update_status(self) -> None:
        visible = len(self.grid.images)
        selected = len(self._selected)
        self._sync_remove_button()
        if selected:
            self.status_label.setText(f"{selected} of {visible} photos")
            return
        self.status_label.setText(f"{visible} photos")

    def _sync_remove_button(self) -> None:
        if hasattr(self, "remove_button"):
            self.remove_button.setEnabled(bool(self._selected) and self._catalog is not None)

    def _bind_removal_keys(self) -> None:
        self._removal_key(Qt.Key.Key_Delete)
        self._removal_key(Qt.Key.Key_Backspace)

    def _removal_key(self, key: Qt.Key) -> None:
        shortcut = QShortcut(QKeySequence(key), self.grid)
        shortcut.setContext(Qt.ShortcutContext.WidgetShortcut)
        shortcut.activated.connect(self._ask_removal)

    def _ask_removal(self) -> None:
        if self._catalog is None or not self._selected:
            return
        dialog = RemovalChoiceDialog(self, len(self._selected))
        if dialog.exec() != QDialog.DialogCode.Accepted:
            return
        self._remove_selected(dialog.deletes_original())

    def _remove_selected(self, delete_original: bool) -> None:
        if self._catalog is None:
            return
        remove_indexes(self._catalog, _photo_ids(self._selected), delete_original)
        self._load_all_photographs()
        self.catalog_changed.emit()

    def _request_import(self) -> None:
        self.import_requested.emit()

    def _export_selected(self) -> None:
        if self._catalog is None:
            self.status_label.setText("Open a catalog to export.")
            return
        dialog = ExportDialog(self, self._catalog, _photo_ids(self._selected))
        if dialog.exec() == QDialog.DialogCode.Accepted:
            self._run_export(dialog)

    def _run_export(self, dialog: ExportDialog) -> None:
        report = export_photos(self._catalog, _photo_ids(self._selected), dialog.destination(), dialog.preset())
        self.status_label.setText(report_summary(report))

    def resizeEvent(self, event) -> None:
        super().resizeEvent(event)
        if hasattr(self, "grid"):
            self._apply_grid()
            self._paint_previews()


def _photo_ids(paths: list[Path]) -> list[int]:
    found = [photo_id_of_index(path) for path in paths]
    return [photo_id for photo_id in found if photo_id is not None]


def thumb_cell(slider_value: int, viewport_width: int) -> tuple[int, int]:
    columns = max(2, 12 - slider_value)
    width = max(240, viewport_width)
    return columns, max(90, (width - (columns - 1) * 8) // columns)


def _scroll(widget: QWidget) -> QScrollArea:
    area = QScrollArea()
    area.setWidgetResizable(True)
    area.setFrameShape(QScrollArea.Shape.NoFrame)
    area.setWidget(widget)
    return area


def _show_pixmap(label: QLabel, image: QImage, size) -> None:
    if image.isNull() or size.width() < 2 or size.height() < 2:
        label.setPixmap(QPixmap())
        label.setText("No photo selected")
        return
    pixmap = QPixmap.fromImage(image)
    label.setPixmap(pixmap.scaled(size, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.SmoothTransformation))


def _modified_text(path: Path) -> str:
    try:
        stamp = datetime.fromtimestamp(path.stat().st_mtime)
    except OSError:
        return ""
    return stamp.strftime("%Y-%m-%d %H:%M")


def _meta_value() -> QLabel:
    label = QLabel("-")
    label.setWordWrap(False)
    label.setMinimumWidth(48)
    label.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Preferred)
    label.setStyleSheet(f"font-size: {Density.BODY_PX}px; color: rgb(220, 220, 220);")
    return label


def _set_meta(label: QLabel, text: str) -> None:
    label.setToolTip(text)
    width = max(48, label.width() or 140)
    label.setText(label.fontMetrics().elidedText(text, Qt.TextElideMode.ElideMiddle, width))


def _library_style() -> str:
    return StyleSheet.LIGHTROOM
