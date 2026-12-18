#!/usr/bin/env python3
"""Build the final course report (.docx) from the measured project data.

Run:  python3 report/build_report.py
Output: report/Final Project Report.docx
"""
import json
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from docx import Document
from docx.enum.section import WD_SECTION, WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import (WD_ALIGN_PARAGRAPH, WD_BREAK,
                            WD_TAB_ALIGNMENT, WD_TAB_LEADER)
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Inches, Pt, RGBColor
from docx.enum.style import WD_STYLE_TYPE

HERE = os.path.dirname(os.path.abspath(__file__))
HEADINGS_JSON = os.path.join(HERE, "headings.json")
TOC_PAGES_JSON = os.path.join(HERE, "toc_pages.json")
HEADINGS = []
FIG = os.path.join(HERE, "figures")
os.makedirs(FIG, exist_ok=True)

TITLE = ("Design, Implementation and Performance Analysis of a Relational "
         "E-Commerce Database in MySQL")
NAME = "Project team"
SID = ""
NAME2 = ""
SID2 = ""
MAJOR = "Computer Science and Technology"
TUTOR = ""
DATE_CN = "2026 年 12 月 20 日"

# ---------------------------------------------------------------- real data
CATEGORY_REVENUE = [
    ("Laptops", 76.83), ("Electronics", 57.32), ("Phones", 48.08),
    ("Audio", 34.66), ("Kitchen Appliances", 30.97), ("Home & Kitchen", 28.74),
    ("Cookware", 25.13), ("Sports", 23.02), ("Fitness", 21.31),
    ("Database", 17.35), ("Books", 15.31), ("Fiction", 13.51),
]
MONTHLY = [("Jan", 7.39), ("Feb", 6.13), ("Mar", 8.65), ("Apr", 7.38),
           ("May", 7.40), ("Jun", 7.37), ("Jul", 7.40), ("Aug", 7.37),
           ("Sep", 7.41), ("Oct", 7.39), ("Nov", 6.20)]
BENCH = [
    ("P2 date-range report", 167, 30),
    ("P4 line_total > 500", 412, 83),
    ("P3 revenue/product", 5661, 454),
    ("P9 analytical view", 326, 325),
]
COUNTS = [("customers", 30030), ("orders", 500048), ("order_lines", 1500067),
          ("products", 3042), ("reviews", 100049), ("returns", 8204)]


def make_figures():
    plt.rcParams.update({"font.family": "serif", "font.serif": ["Times New Roman"],
                         "font.size": 9})

    # Fig 1: revenue per category
    names = [c[0] for c in CATEGORY_REVENUE][::-1]
    vals = [c[1] for c in CATEGORY_REVENUE][::-1]
    fig, ax = plt.subplots(figsize=(6.2, 3.1))
    ax.barh(names, vals, color="#1F497D")
    ax.set_xlabel("Revenue (million CNY)")
    ax.set_title("Revenue by product category (2024-2026)", fontsize=9)
    for i, v in enumerate(vals):
        ax.text(v + 0.6, i, f"{v:.1f}", va="center", fontsize=7)
    ax.set_xlim(0, max(vals) * 1.12)
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "fig_revenue.png"), dpi=300)
    plt.close(fig)

    # Fig 2: before/after, log scale
    labels = [b[0] for b in BENCH]
    before = [b[1] for b in BENCH]
    after = [b[2] for b in BENCH]
    x = range(len(BENCH))
    fig, ax = plt.subplots(figsize=(6.2, 2.8))
    w = 0.36
    ax.bar([i - w / 2 for i in x], before, w, label="before", color="#A6A6A6")
    ax.bar([i + w / 2 for i in x], after, w, label="after", color="#1F497D")
    ax.set_yscale("log")
    ax.set_ylabel("Response time (ms, log scale)")
    ax.set_xticks(list(x))
    ax.set_xticklabels(labels, fontsize=8)
    ax.legend(frameon=False, fontsize=8)
    for i, (b, a) in enumerate(zip(before, after)):
        ax.text(i - w / 2, b * 1.12, str(b), ha="center", fontsize=6.5)
        ax.text(i + w / 2, a * 1.12, str(a), ha="center", fontsize=6.5)
    ax.spines[["top", "right"]].set_visible(False)
    ax.set_title("Measured response times before and after indexing", fontsize=9)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "fig_bench.png"), dpi=300)
    plt.close(fig)

    # Fig 3: monthly revenue
    m = [x[0] for x in MONTHLY]
    v = [x[1] for x in MONTHLY]
    fig, ax = plt.subplots(figsize=(6.2, 2.6))
    ax.plot(m, v, marker="o", color="#1F497D", linewidth=1.4, markersize=3.5)
    ax.set_ylabel("Monthly revenue (million CNY)")
    ax.set_ylim(0, max(v) * 1.2)
    ax.grid(axis="y", linestyle=":", linewidth=0.6)
    ax.spines[["top", "right"]].set_visible(False)
    ax.set_title("Monthly revenue, January-November 2026", fontsize=9)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "fig_monthly.png"), dpi=300)
    plt.close(fig)


# ---------------------------------------------------------------- docx utils
def set_run_font(run, size=12, bold=False, italic=False, font="Times New Roman"):
    run.font.name = font
    run.font.size = Pt(size)
    run.bold = bold
    run.italic = italic
    rpr = run._element.get_or_add_rPr()
    rfonts = rpr.find(qn("w:rFonts"))
    if rfonts is None:
        rfonts = OxmlElement("w:rFonts")
        rpr.append(rfonts)
    for attr in ("w:ascii", "w:hAnsi", "w:eastAsia", "w:cs"):
        rfonts.set(qn(attr), font)


def para(doc, text, size=12, bold=False, align="just", first_indent=True,
         space_after=6, space_before=0, italic=False):
    p = doc.add_paragraph()
    p.paragraph_format.line_spacing = 1.25
    p.paragraph_format.space_after = Pt(space_after)
    p.paragraph_format.space_before = Pt(space_before)
    if first_indent:
        p.paragraph_format.first_line_indent = Cm(0.74)
    p.alignment = {"just": WD_ALIGN_PARAGRAPH.JUSTIFY,
                   "center": WD_ALIGN_PARAGRAPH.CENTER,
                   "left": WD_ALIGN_PARAGRAPH.LEFT}[align]
    run = p.add_run(text)
    set_run_font(run, size=size, bold=bold, italic=italic)
    return p


def heading(doc, text, level=1):
    HEADINGS.append([level, text])
    size = {1: 14, 2: 12, 3: 10.5}[level]
    p = doc.add_paragraph(style=f"Heading {level}")
    p.paragraph_format.line_spacing = 1.25
    p.paragraph_format.space_before = Pt(14 if level == 1 else 10)
    p.paragraph_format.space_after = Pt(6)
    if level > 1:
        p.paragraph_format.left_indent = Cm(0.74 if level == 2 else 0)
    run = p.add_run(text)
    set_run_font(run, size=size, bold=True)
    # keep the heading with the following paragraph
    p.paragraph_format.keep_with_next = True
    return p


def caption(doc, text):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.line_spacing = 1.25
    p.paragraph_format.space_after = Pt(10)
    run = p.add_run(text)
    set_run_font(run, size=10, italic=False)


def figure(doc, path, width_in, cap):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(6)
    p.paragraph_format.space_after = Pt(2)
    p.add_run().add_picture(path, width=Inches(width_in))
    caption(doc, cap)


def table(doc, header, rows, widths=None, font=9.5):
    t = doc.add_table(rows=1, cols=len(header))
    t.style = "Table Grid"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    tblPr = t._tbl.tblPr
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    tblPr.append(layout)
    hdr = t.rows[0].cells
    for i, h in enumerate(header):
        hdr[i].text = ""
        p = hdr[i].paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        r = p.add_run(h)
        set_run_font(r, size=font, bold=True)
    for row in rows:
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cells[i].text = ""
            p = cells[i].paragraphs[0]
            r = p.add_run(str(v))
            set_run_font(r, size=font)
    if widths:
        for i, w in enumerate(widths):
            t.columns[i].width = Cm(w)
        for row in t.rows:
            for i, w in enumerate(widths):
                row.cells[i].width = Cm(w)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


SCHEMAS = [
    ("categories", [("category_id", "pk"), ("category_name", "plain"),
                    ("parent_id \u2192 categories.category_id", "fk")]),
    ("suppliers", [("supplier_id", "pk"), ("supplier_name", "plain"),
                   ("country", "plain"), ("contact_email", "u"),
                   ("rating", "plain")]),
    ("products", [("product_id", "pk"), ("sku", "u"), ("product_name", "plain"),
                  ("category_id \u2192 categories.category_id", "fk"),
                  ("supplier_id \u2192 suppliers.supplier_id", "fk"),
                  ("unit_price", "plain"), ("stock_qty", "plain"),
                  ("is_active", "plain"), ("created_at", "plain")]),
    ("supplies", [("supplier_id \u2192 suppliers.supplier_id", "pkfk"),
                  ("product_id \u2192 products.product_id", "pkfk"),
                  ("supply_price", "plain"), ("lead_time_days", "plain")]),
    ("customers", [("customer_id", "pk"), ("full_name", "plain"),
                   ("email", "u"), ("phone", "plain"), ("city", "plain"),
                   ("country", "plain"), ("signup_date", "plain"),
                   ("loyalty_tier", "plain")]),
    ("orders", [("order_id", "pk"),
                ("customer_id \u2192 customers.customer_id", "fk"),
                ("order_date", "plain"), ("status", "plain"),
                ("shipping_city", "plain"), ("total_amount", "plain")]),
    ("order_items", [("order_id \u2192 orders.order_id", "pkfk"),
                     ("product_id \u2192 products.product_id", "pkfk"),
                     ("quantity", "plain"), ("unit_price", "plain"),
                     ("discount_pct", "plain"),
                     ("line_total [generated]", "gen")]),
    ("payments", [("payment_id", "pk"),
                  ("order_id \u2192 orders.order_id", "fk"),
                  ("method", "plain"), ("amount", "plain"),
                  ("paid_at", "plain"), ("status", "plain")]),
    ("returns", [("return_id", "pk"),
                 ("(order_id, product_id) \u2192 order_items(order_id, product_id)", "fk"),
                 ("quantity", "plain"), ("reason", "plain"),
                 ("requested_at", "plain"), ("status", "plain")]),
    ("reviews", [("review_id", "pk"),
                 ("customer_id \u2192 customers.customer_id", "fk"),
                 ("product_id \u2192 products.product_id", "fk"),
                 ("rating", "plain"), ("comment", "plain"),
                 ("review_date", "plain")]),
    ("inventory_movements", [("movement_id", "pk"),
                             ("product_id \u2192 products.product_id", "fk"),
                             ("movement_type", "plain"), ("quantity", "plain"),
                             ("moved_at", "plain"),
                             ("ref_order_id \u2192 orders.order_id (nullable)", "fk"),
                             ("note", "plain")]),
]

PHYSICAL = [
    ("categories", "category_id", "category_name",
     "parent_id \u2192 categories (RESTRICT / CASCADE)", "\u2014"),
    ("suppliers", "supplier_id", "contact_email", "\u2014",
     "chk_suppliers_rating"),
    ("products", "product_id", "sku",
     "category_id \u2192 categories (RESTRICT / CASCADE); "
     "supplier_id \u2192 suppliers (RESTRICT / CASCADE)",
     "chk_products_price, chk_products_stock, chk_products_active"),
    ("supplies", "supplier_id, product_id", "\u2014",
     "supplier_id \u2192 suppliers (CASCADE / CASCADE); "
     "product_id \u2192 products (CASCADE / CASCADE)",
     "chk_supplies_price, chk_supplies_lead"),
    ("customers", "customer_id", "email", "\u2014",
     "chk_customers_tier, chk_customers_signup"),
    ("orders", "order_id", "\u2014",
     "customer_id \u2192 customers (RESTRICT / CASCADE)",
     "chk_orders_status, chk_orders_total"),
    ("order_items", "order_id, product_id", "\u2014",
     "order_id \u2192 orders (CASCADE / CASCADE); "
     "product_id \u2192 products (RESTRICT / CASCADE)",
     "chk_items_qty, chk_items_price, chk_items_discount"),
    ("payments", "payment_id", "\u2014",
     "order_id \u2192 orders (CASCADE / CASCADE)",
     "chk_payments_method, chk_payments_status, chk_payments_amount"),
    ("returns", "return_id", "(order_id, product_id)",
     "(order_id, product_id) \u2192 order_items (CASCADE / CASCADE)",
     "chk_returns_qty, chk_returns_status"),
    ("reviews", "review_id", "(customer_id, product_id)",
     "customer_id \u2192 customers (CASCADE / CASCADE); "
     "product_id \u2192 products (CASCADE / CASCADE)",
     "chk_reviews_rating"),
    ("inventory_movements", "movement_id", "\u2014",
     "product_id \u2192 products (RESTRICT / CASCADE); "
     "ref_order_id \u2192 orders (SET NULL / CASCADE)",
     "chk_mov_type, chk_mov_qty"),
]


def schema_line(doc, rel, items):
    """One relational schema, standard notation: PK underlined, FK italic."""
    p = doc.add_paragraph()
    p.paragraph_format.line_spacing = 1.25
    p.paragraph_format.space_after = Pt(2)
    p.paragraph_format.left_indent = Cm(1.0)
    p.paragraph_format.first_line_indent = Cm(-1.0)
    r = p.add_run(rel + " (")
    set_run_font(r, size=11)
    r.bold = True
    for i, (text, kind) in enumerate(items):
        if i:
            sep = p.add_run(", ")
            set_run_font(sep, size=11)
        r = p.add_run(text)
        set_run_font(r, size=11)
        if kind in ("pk", "pkfk"):
            r.bold = True
            r.underline = True
        if kind in ("fk", "pkfk", "gen"):
            r.italic = True
    r = p.add_run(")")
    set_run_font(r, size=11)
    return p


def load_ddl():
    path = os.path.join(HERE, "..", "01_schema.sql")
    raw = open(path, encoding="utf8").read().splitlines()
    body = "\n".join(l for l in raw if not l.strip().startswith("--"))
    stmts = [st.strip() for st in body.split(";")
             if st.strip().upper().startswith("CREATE TABLE")]
    return stmts


def ddl_block(doc, stmts):
    for stmt in stmts:
        for line in stmt.splitlines():
            p = doc.add_paragraph()
            p.paragraph_format.line_spacing = 1.25
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.space_before = Pt(0)
            r = p.add_run(line.rstrip() if line.strip() else " ")
            set_run_font(r, size=7.5, font="Times New Roman")
        spacer = doc.add_paragraph()
        spacer.paragraph_format.space_after = Pt(4)
        spacer.paragraph_format.line_spacing = 1.0


def page_number_footer(section):
    footer = section.footer
    p = footer.paragraphs[0]
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = p.add_run()
    set_run_font(run, size=9)
    fld = OxmlElement("w:fldSimple")
    fld.set(qn("w:instr"), "PAGE")
    run._r.addnext(fld)


def code_block(doc, lines, caption=None):
    for line in lines:
        p = doc.add_paragraph()
        p.paragraph_format.line_spacing = 1.25
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.left_indent = Cm(0.4)
        r = p.add_run(line)
        set_run_font(r, size=10, font="Times New Roman")
    if caption:
        para(doc, caption, size=9.5, first_indent=False, align="center")


# ---------------------------------------------------------------- document
def build():
    had_headings = os.path.exists(HEADINGS_JSON)
    toc_pages = {}
    if os.path.exists(TOC_PAGES_JSON):
        toc_pages = json.load(open(TOC_PAGES_JSON, encoding="utf8"))
    HEADINGS.clear()
    make_figures()
    doc = Document()

    sec = doc.sections[0]
    sec.page_width, sec.page_height = Cm(21.0), Cm(29.7)
    sec.left_margin = sec.right_margin = Cm(3.0)
    sec.top_margin = sec.bottom_margin = Cm(2.5)
    page_number_footer(sec)

    normal = doc.styles["Normal"]
    normal.font.name = "Times New Roman"
    normal.font.size = Pt(12)
    normal.element.rPr.rFonts.set(qn("w:eastAsia"), "Times New Roman")
    normal.paragraph_format.line_spacing = 1.25
    for level in (1, 2, 3):
        style = doc.styles[f"Heading {level}"]
        style.font.name = "Times New Roman"
        style.font.color.rgb = RGBColor(0, 0, 0)
        style.font.bold = True
        style.element.rPr.rFonts.set(qn("w:ascii"), "Times New Roman")
        style.element.rPr.rFonts.set(qn("w:hAnsi"), "Times New Roman")
        style.element.rPr.rFonts.set(qn("w:eastAsia"), "Times New Roman")
    doc.core_properties.title = TITLE
    doc.core_properties.subject = "Database Fundamentals & Systems course report"
    doc.core_properties.author = NAME + "; " + NAME2
    doc.core_properties.keywords = "relational database, SQL, MySQL, performance analysis"

    # ---------------- cover
    for _ in range(3):
        doc.add_paragraph()
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(30)
    r = p.add_run("Database Fundamentals & Systems")
    set_run_font(r, size=18, bold=True)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("Course Report")
    set_run_font(r, size=16, bold=True)

    for _ in range(3):
        doc.add_paragraph()

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.line_spacing = 1.25
    r = p.add_run("Title: " + TITLE)
    set_run_font(r, size=16, bold=True)

    for _ in range(4):
        doc.add_paragraph()

    for label, value in [("Major:", MAJOR),
                         
                         ]:
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_after = Pt(8)
        r1 = p.add_run(f"{label}   ")
        set_run_font(r1, size=14)
        r2 = p.add_run(value)
        set_run_font(r2, size=14, bold=True)

    for k, (nm, sid) in enumerate(((NAME, SID), (NAME2, SID2))):
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(24 if k == 0 else 2)
        r = p.add_run(nm)
        set_run_font(r, size=14)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(20)
    r = p.add_run("Nanjing University of Information Science & Technology, "
                  "Jiangsu Nanjing 210044")
    set_run_font(r, size=11)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(24)
    r = p.add_run(DATE_CN)
    set_run_font(r, size=14)

    anchor = doc.add_paragraph()   # contents page is inserted before this

    # ---------------- title block, then abstract (template layout)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(6)
    r = p.add_run(TITLE)
    set_run_font(r, size=16, bold=True)

    # Preserve the abstract page spacing without repeating cover details.
    for gap in (0, 4):
        p = doc.add_paragraph()
        p.paragraph_format.space_after = Pt(gap)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(16)
    r = p.add_run("Nanjing University of Information "
                  "Science & Technology, Jiangsu Nanjing 210044")
    set_run_font(r, size=10.5)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(10)
    r = p.add_run("Abstract")
    set_run_font(r, size=14, bold=True)

    para(doc, (
        "Relational databases remain the backbone of commercial information "
        "systems, yet teaching examples are usually too small to expose the "
        "decisions that dominate real deployments: how to constrain data so "
        "that the tested invalid states are rejected, how to express complex questions "
        "in SQL without losing correctness, and how physical design changes "
        "response time. This report presents the design, implementation and "
        "measurement of an e-commerce database in MySQL 8.0 that addresses "
        "those three concerns in one artefact. The schema contains eleven "
        "normalised tables with fourteen foreign keys, more than twenty named "
        "check constraints, a composite primary key and a stored generated "
        "column; it is populated with 30,030 customers, 500,048 orders and "
        "1,500,067 order lines so that performance can be measured rather "
        "than guessed. Twenty-two analysis queries cover the whole syllabus, "
        "including set operators, correlated subqueries, quantified "
        "comparisons, common table expressions and relational division, and "
        "five of them are solved in more than one formulation so that the "
        "alternatives can be compared. Seven views, two of them updatable with "
        "check options, provide a controlled reporting layer, four triggers "
        "maintain stock and order totals, two stored "
        "procedures wrap order placement and a cursor-driven revenue report in "
        "explicit transactions, and four server accounts demonstrate privilege separation. Measurements taken with "
        "EXPLAIN ANALYZE and repeated wall-clock runs show a 12.5-fold "
        "improvement for product revenue aggregation, a 5.6-fold improvement "
        "for the date-range report and a 5.0-fold improvement for selective scans, "
        "while one plausible index is shown to be worthless and removed. The "
        "work concludes that selectivity, plan stability and constraint "
        "design matter far more than the raw number of indexes."),
        size=12)

    p = doc.add_paragraph()
    p.paragraph_format.line_spacing = 1.25
    r1 = p.add_run("Keywords: ")
    set_run_font(r1, size=10.5, bold=True)
    r2 = p.add_run("relational database; SQL; database design; query "
                   "optimisation; MySQL")
    set_run_font(r2, size=10.5)

    doc.add_page_break()

    # ---------------- 1 Introduction
    heading(doc, "1  Introduction", 1)
    para(doc, (
        "Almost every information system stores its state in a database "
        "management system, and almost every application developer interacts "
        "with one daily. The purpose of this project is therefore not to "
        "write a program that uses a database, but to build the database "
        "itself and to justify its design with evidence. The report follows "
        "the structure required by the course: the development of database "
        "technology, the architecture of a database system, current research "
        "directions, the application landscape, an application case study and "
        "a performance analysis."))

    heading(doc, "1.1  Database development", 2)
    para(doc, (
        "Before database management systems existed, applications stored "
        "their data in ordinary files, and the consequences are well "
        "documented: the same fact is repeated in several files, so updates "
        "produce inconsistency; each new question requires a new program, so "
        "data is difficult to access; data is isolated in incompatible "
        "formats; integrity rules live inside application code, so they are "
        "hard to add or change; and a failure in the middle of a multi-step "
        "update leaves the files in a partially updated state. The relational "
        "model proposed by Codd in 1970 replaced file structure with a "
        "mathematical relation and made data independent of the programs that "
        "read it, and the SQL language that grew out of System R and Ingres "
        "made that model accessible to ordinary programmers. Each of the five "
        "defects above is answered directly in this project: redundancy is "
        "removed by normalisation and by a unique constraint on the customer "
        "email address; access is uniform because every question is a "
        "declarative statement rather than a program; format isolation "
        "disappears because all data lives in one schema; integrity is "
        "declared once as primary keys, foreign keys and check constraints "
        "instead of being re-implemented in each application; and atomicity "
        "is guaranteed by the transaction manager, so the statement that "
        "recomputes an order total either completes or leaves the previous "
        "value untouched."))

    heading(doc, "1.2  Database system development", 2)
    para(doc, (
        "A database system is more than a collection of tables: it is a set "
        "of programs that turns a declarative request into physical work. The "
        "storage manager organises pages, maintains the buffer pool and keeps "
        "the data dictionary; the query processor parses a statement, "
        "rewrites it into relational algebra, chooses an access path using "
        "statistics and executes the resulting plan; the transaction manager "
        "enforces atomicity, consistency, isolation and durability, while the "
        "concurrency control component prevents two sessions from corrupting "
        "each other. The administrator defines the schema, specifies the "
        "constraints, grants authority and monitors performance."))
    para(doc, (
        "This project exercises each layer deliberately. The schema layer is "
        "the eleven-table definition with named constraints. The dictionary "
        "layer is queried in the self-check script, which reads "
        "information_schema to verify that fourteen foreign keys, more than "
        "twenty check constraints and five optimisation indexes really exist. "
        "The authorisation layer is demonstrated by three accounts whose "
        "privileges differ, including a revocation drill. The query processor "
        "is studied directly: section 4 compares plans produced by the "
        "optimiser for identical logical questions, and shows that removing "
        "one redundant index changes the chosen plan and improves the "
        "response time by an order of magnitude. Isolation and durability are "
        "not simulated; they are properties of InnoDB [6] that the project relies "
        "on when a multi-million-row load is interrupted and rolled back "
        "cleanly."))

    heading(doc, "1.3  Frontier research", 2)
    para(doc, (
        "The research frontier has moved in four directions that are visible "
        "even from a single-node installation. First, vector databases and "
        "approximate nearest-neighbour indexes have become the storage layer "
        "for retrieval-augmented generation, so a product catalogue of the "
        "kind modelled here would today also store embeddings and answer "
        "similarity questions next to exact SQL predicates. Second, "
        "storage-compute disaggregation and serverless databases separate the "
        "durable log from the compute that queries it, which changes the cost "
        "model of the benchmark in section 4 from disk latency to network "
        "round-trips. Third, HTAP systems and lakehouse formats such as "
        "Iceberg and Delta dissolve the boundary between the transactional "
        "schema used here and the analytical copy that a reporting workload "
        "would normally use. Fourth, hardware-conscious execution, from "
        "vectorised interpretation to SIMD kernels and CXL-attached memory, "
        "is why an analytical engine such as DuckDB can scan a column faster "
        "than a row store can filter it. The SQL features used in this "
        "project - window functions, recursive common table expressions, "
        "generated columns and EXPLAIN ANALYZE - are established SQL features [7]. Current research extends "
        "this foundation with learned optimisation, vector retrieval, "
        "disaggregated storage and hardware-conscious execution [8-10]."))

    # ---------------- 2 Applications
    heading(doc, "2  Database applications", 1)
    para(doc, (
        "Databases appear in banking, airline reservation, university "
        "registration, retail sales, manufacturing supply chains and human "
        "resources, and the reason is structural rather than historical: all "
        "of these domains consist of master data, a stream of events that "
        "reference that master data, and attributes that only make sense in "
        "combination. The banking schema used in the lectures [11] - branch, "
        "account, customer, depositor, loan, borrower - is the canonical "
        "example, and it is isomorphic to the schema built here: customers "
        "correspond to customers, products to accounts, and orders to the "
        "depositor relation that links the two."))
    para(doc, (
        "Recognising that isomorphism is what makes a course project "
        "transferable. The library schema used in the twelve experiments has "
        "members, books and loans; the store has customers, products and "
        "order items; the bank has customers, accounts and depositors. In all "
        "three, one relation holds parties, one holds resources, and one "
        "resolves the many-to-many relationship while carrying the attributes "
        "of the event itself, such as a date, a quantity or a price. Every "
        "query technique practised on one of them transfers unchanged to the "
        "others: a left join that finds books never borrowed finds products "
        "never sold, and a division query that finds members who borrowed "
        "every book finds customers who bought every title in a category."))
    para(doc, (
        "The application layer is deliberately out of scope. The deliverable "
        "specified by the course is the electronic database itself, and "
        "adding a web front end would add presentation code without adding "
        "evidence about design or performance. What the database does provide "
        "for such a front end is a stable interface: seven views expose "
        "exactly the shapes a user interface needs, and the privilege model "
        "ensures that a point-of-sale account can write orders and order "
        "lines but cannot read salaries, drop tables or alter the catalogue."))

    # ---------------- 3 Case
    heading(doc, "3  Specific application case", 1)
    heading(doc, "3.1  Requirements and scope", 2)
    para(doc, (
        "The case study is a campus online store that sells electronics, "
        "books, kitchenware and sports equipment. Functional requirements "
        "are: browse a catalogue of products grouped in a two-level category "
        "hierarchy; place orders containing several lines with individual "
        "quantities and discounts; record payment; accept returns; and "
        "collect customer reviews. Non-functional requirements are the ones "
        "that shape the schema: the tested structural and domain rules must be enforced by the database, "
        "reporting must not require a second copy of the data, privileges "
        "must follow job roles, and the response time of the reporting "
        "queries must stay within interactive limits as the data grows. The "
        "explicit non-goals are a graphical interface, a payment gateway and "
        "a recommendation engine; each would be a separate project."))

    heading(doc, "3.2  Conceptual design", 2)
    para(doc, (
        "The conceptual model contains eleven relations covering "
        "catalogue, suppliers, customers, orders, payments, returns, reviews "
        "and stock events. Categories form a hierarchy through a self-reference, "
        "so a product may belong to either a parent or a leaf category, "
        "and recursive queries expose the complete hierarchy. Products are "
        "supplied by suppliers, and because a supplier can supply many "
        "products while a product can be sourced from several suppliers, the "
        "relationship is many-to-many and becomes the supplies table. "
        "Customers place orders; an order has one or more order lines, and "
        "each line refers to exactly one product with its own quantity and "
        "discount. A return refers to one specific order line rather than to "
        "an order, which is why the returns table carries a composite "
        "foreign key to the order_items primary key. Reviews are written by a "
        "customer about a product, at most once per pair. Finally, inventory "
        "movements record stock changes; the reference to an order is "
        "nullable because stock can also be received without a sale, and that "
        "nullability is what later makes a genuine full outer join necessary."))
    para(doc, (
        "Two design decisions deserve justification. The order total is "
        "stored in the order header even though it can be derived from the "
        "lines; this is a deliberate denormalisation for reporting, and "
        "consistency is not left to the application but restored by a "
        "grouped common table expression in section 3.5. The second decision "
        "is the category hierarchy: a single self-referencing table avoids "
        "the alternative of one table per level, and MySQL 8.0 answers "
        "hierarchy questions with a recursive common table expression instead "
        "of repeated self-joins."))
    # --- landscape page for the full-width ER diagram ---
    land = doc.add_section(WD_SECTION.NEW_PAGE)
    land.orientation = WD_ORIENT.LANDSCAPE
    land.page_width, land.page_height = Cm(29.7), Cm(21.0)
    land.left_margin = land.right_margin = Cm(1.8)
    land.top_margin = land.bottom_margin = Cm(1.2)
    figure(doc, os.path.join(FIG, "fig_er.png"), 7.4,
           "Fig. 1  Physical schema: arrows point from the referencing table "
           "(N) to the referenced key (1); label = foreign-key column; "
           "dashed arrow = nullable foreign key")
    # --- back to portrait ---
    port = doc.add_section(WD_SECTION.NEW_PAGE)
    port.orientation = WD_ORIENT.PORTRAIT
    port.page_width, port.page_height = Cm(21.0), Cm(29.7)
    port.left_margin = port.right_margin = Cm(3.0)
    port.top_margin = port.bottom_margin = Cm(2.5)
    para(doc, (
        "Figure 1 shows the resulting physical model. Every arrow runs from "
        "the referencing table, marked N on the many side, to the referenced "
        "key, marked 1 on the one side, and carries the name of the "
        "foreign-key column on the edge. The dashed arrow is the nullable "
        "reference from inventory movements to orders, and the loop on "
        "categories is the self-reference that makes the hierarchy."))

    table(doc,
          ["Relation", "Purpose", "Key design point"],
          [["categories", "two-level hierarchy", "self FK, ON UPDATE CASCADE"],
           ["suppliers", "vendors", "named CHECK on rating"],
           ["products", "catalogue", "CHECK price > 0, unique SKU"],
           ["supplies", "supplier-product M:N", "composite primary key"],
           ["customers", "buyers", "nullable phone, unique email"],
           ["orders", "order header", "status domain, stored total"],
           ["order_items", "order lines", "composite PK, generated line_total"],
           ["payments", "money received", "CHECK on method, status, amount"],
           ["returns", "returned lines", "composite FK to order_items"],
           ["reviews", "ratings", "unique (customer, product)"],
           ["inventory_movements", "stock audit trail", "nullable order reference"]],
          widths=[3.4, 4.4, 7.2])
    caption(doc, "Table 1  The eleven relations and their design rationale")

    heading(doc, "3.3  Logical design and normalisation", 2)
    heading(doc, "3.3.1  Relation schemas (output of the logical design)", 3)
    para(doc, (
        "Translating the conceptual model into the relational model produces "
        "one relation schema per entity type and per many-to-many association. "
        "The schemas below are the output of the logical design step and are "
        "written in the standard notation R(A1, A2, ...): the primary key is "
        "underlined and bold, every foreign key is italic and carries an arrow "
        "to the attribute it references, and the last attribute of order_items "
        "is the stored generated column."))
    for rel, items in SCHEMAS:
        schema_line(doc, rel, items)
    para(doc, (
        "Notation: underlined bold = primary key (composite keys underline "
        "each member); italic = foreign key, the arrow points to the "
        "referenced relation and attribute; \u201c[generated]\u201d marks a "
        "stored generated column."), size=9.5, first_indent=False,
        space_before=4)

    heading(doc, "3.3.2  Normalisation and the one deliberate denormalisation", 3)
    para(doc, (
        "Every relation is in third normal form. The argument is short for "
        "each of them: the non-key attributes of products depend on the "
        "product and on nothing else, so category and supplier appear only as "
        "foreign keys; the attributes of order_lines depend on the pair "
        "(order, product), which is therefore the primary key, and neither "
        "member of the pair alone determines the quantity; customers store no "
        "information about their orders, so a customer with no history is "
        "still representable; and returns depend on the order line they "
        "reverse, not on the order as a whole, which is why the key is "
        "composite. The category name is not repeated in products, so "
        "renaming a category is a single-row update that propagates through a "
        "cascading foreign key."))
    para(doc, (
        "The single exception is orders.total_amount, a derived attribute. "
        "Normalisation theory would move it out, but every reporting query "
        "needs it, and recomputing a sum over 1.5 million lines for each order "
        "in a list is unacceptable. The project keeps the column and defines "
        "a repair statement that recomputes all totals from the lines in one "
        "pass; section 3.5 shows the statement, the injected drift that it "
        "repairs, and the verification query that proves zero drift "
        "afterwards. This is the standard trade-off between write-time cost "
        "and read-time cost, made explicit rather than hidden."))

    heading(doc, "3.4  Physical design", 2)
    para(doc, (
        "Monetary values use DECIMAL(12,2) and never floating point, because "
        "binary floating point cannot represent one tenth exactly and "
        "comparisons such as price > 90 would then depend on representation "
        "error. Character data uses utf8mb4 so that product names and "
        "customer names in any language are stored without conversion, and "
        "all tables use InnoDB, which provides row-level locking, crash "
        "recovery and foreign keys. Referential actions are chosen per "
        "relationship rather than uniformly: deleting an order cascades to "
        "its lines and payments because they have no meaning alone; deleting "
        "a product is restricted because order history must remain "
        "explainable; renaming a category or a product identifier cascades "
        "because the business key changes while the entity does not; and "
        "deleting an order sets the inventory reference to null instead of "
        "destroying the audit trail."))
    para(doc, (
        "Order lines carry a stored generated column, line_total, computed as "
        "quantity multiplied by unit price reduced by the discount. Because "
        "the expression is deterministic, InnoDB keeps it consistent for "
        "every insert and update, and because it is STORED it can be indexed. "
        "That single decision is worth a factor of five for selective "
        "queries and is the basis of the largest improvement measured in "
        "section 4. Constraints are named rather than anonymous, so an error "
        "message identifies the rule that failed: a violation reports "
        "chk_items_discount instead of an unnamed check constraint."))

    heading(doc, "3.4.1  Physical tables", 3)
    para(doc, (
        "The physical tables are the concrete InnoDB tables created in "
        "schema shop_lab. Table 2 summarises each relation with its primary "
        "key, unique keys, foreign keys together with their ON DELETE and "
        "ON UPDATE actions, and the named check constraints; the complete "
        "CREATE TABLE statements that produce these tables follow in "
        "section 3.4.2."))
    table(doc,
          ["Relation", "Primary key", "Unique keys",
           "Foreign keys \u2192 referenced table (ON DELETE / ON UPDATE)",
           "Named CHECK constraints"],
          [[r[0], r[1], r[2], r[3], r[4]] for r in PHYSICAL],
          widths=[2.2, 1.8, 1.7, 5.0, 4.3], font=7.2)
    caption(doc, "Table 2  Physical table summary: keys, referential actions "
                 "and check constraints (all tables use InnoDB and utf8mb4)")

    heading(doc, "3.4.2  Physical table definitions (DDL)", 3)
    para(doc, (
        "The statements below are the data-definition statements that create "
        "the eleven physical tables of schema shop_lab (MySQL 8.0, InnoDB, "
        "utf8mb4), taken verbatim from 01_schema.sql. The five secondary "
        "indexes added during the performance analysis are created separately "
        "in 06_performance.sql."))
    ddl_block(doc, load_ddl())

    heading(doc, "3.5  Query implementation", 2)
    para(doc, (
        "Twenty-two queries cover the syllabus. The first group is selection, "
        "projection and ordering in the sense of relational algebra: choosing "
        "columns is projection, choosing rows is selection, and the order of "
        "the result is a presentation concern that SQL adds on top. The "
        "second group is aggregation and joining: counting rows, summing "
        "amounts, and distinguishing an inner join, which loses unmatched "
        "rows, from a left join, which preserves them. The distinction is not "
        "cosmetic; counting loan identifiers instead of rows in a left join is "
        "what makes a product with no sales report zero rather than one."))
    para(doc, (
        "The third group is the set operators. Union removes duplicates while "
        "union all preserves them, and the measured difference on the same "
        "two predicates is 18 rows against 23, which makes the duplicate "
        "removal visible. Intersect answers 'both' questions, such as the "
        "customer who bought in two categories, and except answers 'one but "
        "not the other'; the reversed except returns a different set, which "
        "demonstrates that the operator is not commutative. MySQL has no full "
        "outer join, so the report shows the standard emulation, a left join "
        "unioned with a right join, on a case where both sides genuinely "
        "contribute: orders without a stock movement on one side and stock "
        "received without an order on the other."))
    para(doc, (
        "The fourth group is subqueries and quantified comparisons. A "
        "membership test with in is safe only when the inner column is not "
        "nullable; when it is, not in returns no rows at all, because "
        "comparing with null yields unknown and a single unknown defeats the "
        "whole conjunction. The project measures exactly that: the not-in "
        "form returns zero rows while the equivalent not-exists form returns "
        "orders with no referenced movement. Both sides compare order_id, "
        "so the example is a meaningful anti-join explained by three-valued "
        "logic rather than by a bug. Quantified comparisons are shown on a fixed reference "
        "set of two fitness prices, where greater than some selects six "
        "titles and greater than all selects none, which is the clearest "
        "possible demonstration that the two quantifiers are not "
        "interchangeable."))
    para(doc, (
        "Q02 also contains LIKE, BETWEEN, IN, IS NULL and DISTINCT. The fifth group is relational division, the operation that answers "
        "'for all' questions and the one that has no direct SQL keyword. The "
        "requirement is to find customers who bought every curated Database "
        "title. Three formulations are implemented: a double not exists, "
        "which reads as 'there is no required title that this customer did "
        "not buy'; a set difference, which subtracts the observed pairs from "
        "the complete cross product and looks for customers with no "
        "remainder; and a counting formulation, which compares the number of "
        "distinct titles bought with the size of the required set. All three "
        "return exactly one customer, 103, which is the value asserted by the "
        "self-check. The same pattern applied to the many-to-many supplies "
        "table returns the single supplier who covers the whole category, "
        "which is the textbook suppliers-and-parts problem."))
    para(doc, (
        "The sixth group is derived tables, common table expressions and "
        "their use in modification. Aggregating an aggregate, such as finding "
        "the maximum number of orders per customer, fails when written in one "
        "select block, and the project shows both the failing statement and "
        "the derived-table rewrite that separates the two levels of "
        "aggregation. The same layering expressed with a WITH clause is then "
        "used to recompute every order total in one statement: the common "
        "table expression groups the lines, the update joins the header to "
        "the grouped result, and a verification query counts the orders whose "
        "stored total differs from the sum of their lines. Injecting a "
        "deliberate corruption produces a count of one, the repair returns it "
        "to zero, and the whole procedure is idempotent."))
    para(doc, (
        "Finally, the analytical queries use established SQL features [7]: a recursive common table expression materialises "
        "the category tree with a path and a depth, so a category can be "
        "reported together with all of its ancestors; a window function ranks "
        "products inside each category, which avoids the correlated subquery "
        "that older SQL required; and conditional aggregation pivots order "
        "statuses into one row per month."))

    heading(doc, "3.6  Views and security", 2)
    para(doc, (
        "Seven views form the reporting layer. A view is updatable when it "
        "selects from one relation, exposes only attribute names, has no "
        "aggregation, distinct or grouping, and leaves no required column "
        "unmapped; two of the views support checked data entry, and several that do not and "
        "are therefore read-only. The distinction is not academic: attempting "
        "to update an aggregate view raises error 1288, and the report "
        "documents the failure as expected behaviour rather than as a defect."))
    para(doc, (
        "Two views carry a check option. A view of low-stock products is used "
        "to update quantities, and the check option refuses any update that "
        "would move a row outside the view's predicate, so a quantity of "
        "fifty against a view defined by quantities below twenty raises error "
        "1369 and the base row remains unchanged. A second view restricts "
        "order entry to a period, and an insert dated outside that period is "
        "rejected in the same way. This is where the security argument "
        "becomes concrete: the point of a view with a check option is that "
        "the rule cannot be bypassed by a client that talks to the view "
        "instead of to the table."))
    para(doc, (
        "Authorization is demonstrated with four server accounts. The clerk "
        "may write orders and lines and use the checked order-entry view, but "
        "may not delete orders or read base products, customers or payments. "
        "The analyst can read only reporting views. A locked account defines the views. The administrator defines the procedures. Tests connect as the "
        "actual users to verify allowed and denied actions, including "
        "rejection of an out-of-range insert by the view check option. An "
        "import requires a separate administrator step to recreate these "
        "server-level users, because a schema dump does not contain them."))

    heading(doc, "3.7  Triggers for stock integrity", 2)
    para(doc, (
        "Most integrity rules are declarative, but one is not: when an order "
        "line is inserted the stock of the referenced product must decrease by "
        "exactly the ordered quantity, and when a line is deleted the stock must "
        "come back. Four triggers implement the rule so that every client - the "
        "application, a manual insert or a future service - obeys it identically. "
        "A before-insert trigger rejects a line whose quantity exceeds the "
        "available stock. A before-update trigger checks additional quantity "
        "and rejects product replacement; the supported workflow is to delete "
        "the old line and insert the new one in a transaction. After triggers "
        "restore stock and recompute order totals when the generated line "
        "value is visible. The demonstration inserts four "
        "copies of a title with stock 70 and observes 66, reduces the quantity "
        "to two and observes 68, deletes the line and observes 70 again, and "
        "finally attempts to order 9,999 copies, which is refused with SQLSTATE "
        "45000 (error 1644) and leaves the stock unchanged. The check constraint "
        "states the non-negative-stock invariant, while triggers maintain "
        "stock and totals for every supported line change. Twenty-two "
        "behavioural assertions test these paths, including product "
        "replacement, excessive updates, rollback and invalid procedure "
        "inputs. The inventory seed is explicitly synthetic: it is not a "
        "reconciled opening-balance ledger."))

    heading(doc, "3.8  Stored procedures and transactions", 2)
    para(doc, (
        "Two stored procedures add the procedural side of SQL on top of the "
        "declarative schema, following the Experiment 12 tasks. "
        "sp_place_order(customer, product, quantity, OUT order_id, OUT status) "
        "places an order atomically: it starts a transaction, reads the "
        "product row with SELECT ... INTO ... FOR UPDATE, rejects an unknown "
        "customer or a quantity beyond the available stock by rolling back and "
        "reporting a status, and otherwise inserts the order and its line, "
        "recomputes the order total and commits. The transaction boundary "
        "matters because the insert fires the stock trigger of section 3.7 and "
        "the total update touches a second table; either both happen or neither "
        "does. An EXIT HANDLER for SQLEXCEPTION rolls back on any unexpected "
        "error. In the demonstration a valid order for two copies returns order "
        "999101 with status placed, moves stock from 70 to 68 and stores a "
        "total of 90.00; requesting 9,999 copies returns 'rejected: only 68 in "
        "stock' and leaves stock untouched; an unknown customer is rejected the "
        "same way. sp_category_revenue_cursor(threshold) shows the other "
        "classic procedural construct: it declares a CURSOR over the twelve "
        "categories, loops with FETCH and a NOT FOUND handler, computes the "
        "order-line count and revenue for each category with SELECT ... INTO, "
        "writes the result with a CASE band (high or low against the "
        "threshold) into a report table, and closes the cursor. The call with a "
        "threshold of 25,000,000 classifies seven categories as high and five "
        "as low, and the revenues agree with the direct aggregation query."))

    heading(doc, "3.9  Verification and known limits", 2)
    para(doc, (
        "The supplied database dump was imported into a clean MySQL 8.0.44 "
        "instance and the project was rebuilt from the SQL files. The "
        "self-check validates 30 structural, query and data assertions. The "
        "behavioural suite adds 22 assertions for stock and order-total "
        "maintenance, product replacement, excessive updates, rollback and "
        "procedure errors. Privilege checks connect as the actual clerk and "
        "analyst users rather than inferring access from GRANT statements. "
        "The evidence is retained in results/selfcheck.txt and "
        "results/regression_tests.txt."))
    para(doc, (
        "The synthetic bulk orders repeat a modular date pattern for "
        "reproducible benchmarks; they are not a claim of calendar-realistic "
        "customer behaviour. Inventory movements are likewise synthetic "
        "examples, not a reconciled opening-stock ledger. Returns marked "
        "refunded now have matching returned-order and refunded-payment "
        "states. These limits are disclosed deliberately: the project "
        "demonstrates database mechanisms without pretending to be a "
        "production accounting or warehouse system."))
    code_block(doc, [
        "PASS  stock deduction, quantity increase/decrease and deletion",
        "PASS  product replacement rejected; excessive update rejected clearly",
        "PASS  order totals follow insert/update/delete and rollback restores state",
        "PASS  analyst reads views, not base tables; clerk uses checked order view",
        "PASS  22 behavioural assertions + 30 project self-checks",
    ], caption="Verification excerpt from the automated regression suite")

    # ---------------- 4 Performance
    heading(doc, "4  Performance analysis", 1)
    heading(doc, "4.1  Method", 2)
    para(doc, (
        "Measurement is only meaningful if the conditions are stated. All "
        "tests run on the same Windows installation of MySQL 8.0.44 with the "
        "same data, 30,030 customers, 500,048 orders and 1,500,067 order "
        "lines. The schema is created without secondary indexes so that the "
        "before state is genuinely unoptimised. Each statement is first "
        "captured with EXPLAIN ANALYZE, which reports the server-side time of "
        "the actual plan and therefore excludes client start-up overhead, and "
        "then timed five times from the command line after one untimed "
        "warm-up run; the median is reported. The client round-trip overhead "
        "measured with a trivial statement is 30 milliseconds, so differences "
        "below roughly 10 milliseconds are treated as noise rather than as "
        "results. Every number in this section is reproduced by "
        "06_performance.sql and by the benchmark script shipped with the "
        "project."))

    heading(doc, "4.2  Indexes that paid off", 2)
    para(doc, (
        "Three indexes produce large and reproducible improvements. A "
        "short date-range report falls from 167 to 30 milliseconds, "
        "a factor of 5.6, because a range scan on order_date visits only "
        "7 rows instead of reading all 500,048 orders. A selective filter on "
        "the generated column, counting lines above five hundred, falls from "
        "412 to 83 milliseconds, a factor of 5.0, because the index on "
        "line_total makes the predicate a range scan and the count a "
        "covering read. The largest effect is the product revenue "
        "aggregation, which falls from 5,661 to 454 milliseconds, a factor of "
        "12.5, and its explanation is the most instructive part of the "
        "experiment."))
    para(doc, (
        "A composite index on product and line total was created to make the "
        "aggregation read only the index instead of the table. The first "
        "measurement showed no improvement at all, and EXPLAIN ANALYZE "
        "revealed why: the optimiser was still choosing the narrower "
        "single-column foreign key index on product, because that index is "
        "smaller and the cost model prefers it for an ordered scan. The "
        "covering index only became effective after the redundant "
        "single-column index was dropped; the composite index still satisfies "
        "the foreign key, so the constraint remains valid, and the optimiser "
        "then had no cheaper alternative. This is a case where the index was "
        "necessary but not sufficient, and where the plan, not the schema, "
        "was the real problem."))
    figure(doc, os.path.join(FIG, "fig_bench.png"), 5.6,
           "Fig. 2  Response time before and after indexing, log scale "
           "(median of 5 runs)")

    heading(doc, "4.3  A rejected hypothesis", 2)
    para(doc, (
        "The fourth experiment tests an index that seems reasonable and turns "
        "out to be worthless: orders.status takes only six distinct values "
        "over half a million rows. Indexing it was expected to accelerate "
        "status filters; the saved wall-clock results show no material "
        "improvement (29/30 ms with versus 29/31 ms without in three runs), while "
        "execution-plan analysis showed that selecting one third of the table "
        "through the index can be slower. The index was removed, and the negative result is kept as "
        "part of the evidence. The lesson is that an index helps in "
        "proportion to its selectivity: a column whose values partition the "
        "table into six parts cannot narrow a scan enough to repay the extra "
        "writes and the extra random reads."))

    heading(doc, "4.4  Rewrites and plan stability", 2)
    para(doc, (
        "Three questions were posed in more than one formulation to separate "
        "logical equivalence from physical cost. The membership question, "
        "'which customers bought this product', was written with in, with "
        "exists and as a join; all three produce similar base-table access paths and times of "
        "about 30 milliseconds, which shows that the optimiser "
        "normalises these forms and that readability should decide between "
        "them. The correlated aggregate, 'which customers spent more than one "
        "hundred thousand', was written as a correlated subquery and as a "
        "grouped common table expression; both take about 2.1 seconds in the saved Windows measurements. "
        "EXPLAIN ANALYZE still labels the subquery dependent and executes "
        "it once per customer; the CTE performs a grouped aggregation. This "
        "is not evidence of automatic decorrelation or inherent speed gain. The analytical view "
        "is not slower than the query it wraps, 325 milliseconds against 326, "
        "because both statements incur the same underlying aggregation "
        "work; the execution plan exposes the expanded view and window "
        "function. Taken together these three results argue that "
        "the choice of formulation matters less than the choice of index, but "
        "that a formulation which keeps a stable plan is worth preferring "
        "when the physical design changes."))

    heading(doc, "4.5  Scaling limits", 2)
    para(doc, (
        "The data directory for this workload is roughly 164 megabytes of "
        "tables and 137 megabytes of indexes in the clean rebuild, which exceeds the default "
        "InnoDB buffer pool of 128 megabytes; part of every full scan is "
        "therefore served from the operating system cache rather than from "
        "the database's own memory. That is precisely the regime in which a "
        "covering index pays for itself, and it is also the reason the "
        "aggregation improved by an order of magnitude once the covering "
        "index was actually used. A production deployment would raise the "
        "buffer pool, partition orders by month so that range reports touch "
        "one partition, and separate the reporting workload onto a replica or "
        "an analytical store. None of those measures is necessary at this "
        "size, but each of them follows from the measurements rather than "
        "from intuition, which is the point of the chapter."))
    figure(doc, os.path.join(FIG, "fig_monthly.png"), 5.6,
           "Fig. 3  Monthly revenue for 2026, computed with a grouped CTE")
    figure(doc, os.path.join(FIG, "fig_revenue.png"), 5.6,
           "Fig. 4  Revenue by category over the whole data set")
    table(doc,
          ["Query", "Before (ms)", "After (ms)", "Factor", "Cause"],
          [["P2 short date-range report", "167", "30", "5.6x", "index on order_date"],
           ["P3 revenue per product", "5661", "454", "12.5x",
            "covering index, redundant FK index removed"],
           ["P4 line_total > 500", "412", "83", "5.0x",
            "index on generated column"],
           ["P1 customer history", "31", "31", "1.0x",
            "FK index already sufficient"],
           ["P5 category price band", "30", "32", "1.0x", "small table"],
           ["P6 in / exists / join", "29-30", "29-30", "1.0x",
            "similar access paths"],
           ["P7 correlated / CTE", "2406 / 2421", "2128 / 2142", "1.1x",
            "dependent subquery versus grouped CTE"],
           ["P8 status index", "29 / 31", "29 / 30", "1.0x",
            "rejected hypothesis, index removed"],
           ["P9 analytical view", "326", "325", "1.0x",
            "view expanded into the query"]],
          widths=[4.0, 2.2, 2.2, 1.5, 5.1])
    caption(doc, "Table 3  Summary of the measured performance experiments")

    # ---------------- 5 Conclusions
    heading(doc, "5  Conclusions", 1)
    para(doc, (
        "This project built a complete relational database rather than an "
        "exercise, and the difference is visible at every layer. Eleven "
        "normalised relations with fourteen foreign keys and more than twenty "
        "named check constraints enforce the tested structural and domain "
        "rules, so the "
        "integrity tests fail in the way the specification predicts: a "
        "duplicate key raises 1062, a null in a required column raises 1048, "
        "a foreign key violation raises 1452 and a parent deletion raises "
        "1451. Twenty-two queries demonstrate that declarative SQL can "
        "express selection, aggregation, set operations, membership, "
        "quantification, recursive structure and division, and that the "
        "hardest of these, division, is expressible in three equivalent ways "
        "whose differences are instructive rather than accidental. Four "
        "triggers maintain stock and order totals for the tested line "
        "changes, and two stored procedures "
        "show how procedural SQL - IN/OUT parameters, cursors and explicit "
        "transactions - is layered on top of the declarative schema."))
    para(doc, (
        "Two findings go beyond the syllabus. The first is that index count "
        "is a poor proxy for performance: one index improved a query by a "
        "factor of twelve only after a competing index was removed, and "
        "another index on a six-valued column improved nothing at all. The "
        "second is that the optimiser, not the author, decides the plan, so "
        "the only way to know whether a design decision helped is to measure "
        "it, keep the plan, and be willing to delete work that did not pay "
        "off. Both findings are recorded as measurements rather than "
        "opinions, which is what the course asks for. The natural next steps "
        "are a transactional application layer, opening-balance and "
        "return-driven inventory reconciliation, two-session concurrency "
        "stress tests, and evaluation of a vector index for semantic product "
        "search."))

    # ---------------- references
    heading(doc, "References", 1)
    refs = [
        "Silberschatz, A., Korth, H. F., Sudarshan, S. Database System "
        "Concepts, 7th ed. New York: McGraw-Hill, 2019.",
        "Codd, E. F. A Relational Model of Data for Large Shared Data Banks. "
        "Communications of the ACM, 1970, 13(6): 377-387.",
        "Date, C. J. An Introduction to Database Systems, 8th ed. Boston: "
        "Addison-Wesley, 2003.",
        "Elmasri, R., Navathe, S. B. Fundamentals of Database Systems, 7th "
        "ed. Hoboken: Pearson, 2015.",
        "Garcia-Molina, H., Ullman, J. D., Widom, J. Database Systems: The "
        "Complete Book, 2nd ed. Hoboken: Pearson, 2008.",
        "Oracle Corporation. MySQL 8.0 Reference Manual: Optimisation, InnoDB "
        "Storage Engine, and EXPLAIN Output. 2024.",
        "Oracle Corporation. MySQL 8.0 Reference Manual: Window Functions and "
        "Common Table Expressions. 2024.",
        "Kleppmann, M. Designing Data-Intensive Applications. Sebastopol: "
        "O'Reilly Media, 2017.",
        "Armbrust, M., Ghodsi, A., Xin, R., Zaharia, M. Lakehouse: A New "
        "Generation of Open Platforms that Unify Data Warehousing and "
        "Advanced Analytics. CIDR, 2021.",
        "Pan, J. J., Wang, J., Li, G. Survey of Vector Database Management "
        "Systems. VLDB Journal, 2024.",
        "Tan, L. Database Fundamentals and Systems: lecture slides L1, L2, L4 "
        "and L5. Nanjing University of Information Science and Technology, "
        "2026.",
        "Course team. Experiment Reports 1-12, Database Fundamentals and "
        "Systems course repository, 2026.",
    ]
    for i, r in enumerate(refs, 1):
        p = doc.add_paragraph()
        p.paragraph_format.line_spacing = 1.25
        p.paragraph_format.left_indent = Cm(0.9)
        p.paragraph_format.first_line_indent = Cm(-0.9)
        p.paragraph_format.space_after = Pt(3)
        run = p.add_run(f"[{i}]  {r}")
        set_run_font(run, size=10.5)

    # ---------------- automatic contents page
    toc = doc.add_paragraph()
    toc.alignment = WD_ALIGN_PARAGRAPH.CENTER
    toc.paragraph_format.page_break_before = True
    toc.paragraph_format.space_after = Pt(18)
    rt = toc.add_run("Contents")
    set_run_font(rt, size=16, bold=True)
    field_p = doc.add_paragraph()
    begin = OxmlElement("w:fldChar")
    begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = r' TOC \o "1-3" \h \z \u '
    separate = OxmlElement("w:fldChar")
    separate.set(qn("w:fldCharType"), "separate")
    placeholder = OxmlElement("w:t")
    placeholder.text = "Right-click here and choose Update Field to refresh the contents."
    end_field = OxmlElement("w:fldChar")
    end_field.set(qn("w:fldCharType"), "end")
    rr = field_p.add_run()
    set_run_font(rr, size=12)
    rr._r.extend([begin, instr, separate, placeholder, end_field])
    field_p.paragraph_format.line_spacing = 1.25
    anchor._p.addprevious(toc._p)
    anchor._p.addprevious(field_p._p)
    anchor._p.getparent().remove(anchor._p)

    settings = doc.settings._element
    update = OxmlElement("w:updateFields")
    update.set(qn("w:val"), "true")
    settings.append(update)

    with open(HEADINGS_JSON, "w", encoding="utf8") as f:
        json.dump(HEADINGS, f, ensure_ascii=False, indent=1)

    out = os.path.join(HERE, "Final Project Report.docx")
    doc.save(out)
    return out


if __name__ == "__main__":
    path = build()
    print("saved:", path)
