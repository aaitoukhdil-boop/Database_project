#!/usr/bin/env python3
"""Generate the physical schema diagram (fig_er.png) with graphviz.

Notation (plain arrows, conventional ERD direction):
    arrow  : from the referencing table (many side, FK) to the referenced
             table (one side, primary key)
    N / 1  : cardinality at the tail / head of the arrow
    label  : the foreign-key column(s) that carry the relationship

The diagram is drawn directly by graphviz - no manual arrow overlay - so the
arrowheads are graphviz's standard "normal" arrows pointing at the referenced
key.
"""
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "figures")
os.makedirs(OUT, exist_ok=True)

TABLES = {
    "categories": [
        ("category_id", "PK"), ("category_name", "UQ"), ("parent_id", "FK"),
    ],
    "suppliers": [
        ("supplier_id", "PK"), ("supplier_name", ""), ("country", ""),
        ("contact_email", "UQ"), ("rating", ""),
    ],
    "products": [
        ("product_id", "PK"), ("sku", "UQ"), ("product_name", ""),
        ("category_id", "FK"), ("supplier_id", "FK"), ("unit_price", ""),
        ("stock_qty", ""), ("is_active", ""), ("created_at", ""),
    ],
    "supplies": [
        ("supplier_id", "PK,FK"), ("product_id", "PK,FK"),
        ("supply_price", ""), ("lead_time_days", ""),
    ],
    "customers": [
        ("customer_id", "PK"), ("full_name", ""), ("email", "UQ"),
        ("phone", ""), ("city", ""), ("country", ""),
        ("signup_date", ""), ("loyalty_tier", ""),
    ],
    "orders": [
        ("order_id", "PK"), ("customer_id", "FK"), ("order_date", ""),
        ("status", ""), ("shipping_city", ""), ("total_amount", ""),
    ],
    "order_items": [
        ("order_id", "PK,FK"), ("product_id", "PK,FK"), ("quantity", ""),
        ("unit_price", ""), ("discount_pct", ""), ("line_total", "gen"),
    ],
    "payments": [
        ("payment_id", "PK"), ("order_id", "FK"), ("method", ""),
        ("amount", ""), ("paid_at", ""), ("status", ""),
    ],
    "returns": [
        ("return_id", "PK"), ("order_id", "FK"), ("product_id", "FK"),
        ("quantity", ""), ("reason", ""), ("requested_at", ""), ("status", ""),
    ],
    "reviews": [
        ("review_id", "PK"), ("customer_id", "FK"), ("product_id", "FK"),
        ("rating", ""), ("comment", ""), ("review_date", ""),
    ],
    "inventory_movements": [
        ("movement_id", "PK"), ("product_id", "FK"), ("movement_type", ""),
        ("quantity", ""), ("moved_at", ""), ("ref_order_id", "FK null"),
        ("note", ""),
    ],
}

# (child / referencing table, parent / referenced table, FK column, dashed?)
EDGES = [
    ("categories", "categories", "parent_id", False),
    ("products", "categories", "category_id", False),
    ("products", "suppliers", "supplier_id", False),
    ("supplies", "suppliers", "supplier_id", False),
    ("supplies", "products", "product_id", False),
    ("orders", "customers", "customer_id", False),
    ("order_items", "orders", "order_id", False),
    ("order_items", "products", "product_id", False),
    ("payments", "orders", "order_id", False),
    ("returns", "order_items", "order_id, product_id", False),
    ("reviews", "customers", "customer_id", False),
    ("reviews", "products", "product_id", False),
    ("inventory_movements", "products", "product_id", False),
    ("inventory_movements", "orders", "ref_order_id", True),
]


def html_label(name, cols):
    rows = [f'<TR><TD BGCOLOR="#1F497D" ALIGN="CENTER" COLSPAN="2">'
            f'<FONT COLOR="white"><B>{name}</B></FONT></TD></TR>']
    for col, tag in cols:
        if tag == "PK":
            left = "<B><U>" + col + "</U></B>"
            right = "<FONT COLOR='#8B0000'><B>PK</B></FONT>"
        elif tag == "PK,FK":
            left = "<B><U>" + col + "</U></B>"
            right = ("<FONT COLOR='#8B0000'><B>PK</B></FONT> "
                     "<FONT COLOR='#1F497D'>FK</FONT>")
        elif tag == "FK":
            left = col
            right = "<FONT COLOR='#1F497D'>FK</FONT>"
        elif tag == "FK null":
            left = "<I>" + col + "</I>"
            right = "<FONT COLOR='#1F497D'>FK NULL</FONT>"
        elif tag == "UQ":
            left = col
            right = "<FONT COLOR='#555555'>UQ</FONT>"
        elif tag == "gen":
            left = "<I>" + col + "</I>"
            right = "<FONT COLOR='#555555'>gen</FONT>"
        else:
            left = col
            right = ""
        rows.append(f'<TR><TD ALIGN="LEFT">{left}</TD>'
                    f'<TD ALIGN="RIGHT">{right}</TD></TR>')
    return ('<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" '
            'CELLPADDING="3" BGCOLOR="white">' + "".join(rows) + "</TABLE>>")


def build_dot():
    lines = [
        "digraph ER {",
        '  graph [rankdir=LR, splines=spline, nodesep=0.45, ranksep=1.1, '
        'fontname="Times New Roman", fontsize=12, pad=0.15];',
        '  node [shape=plaintext, fontname="Times New Roman", fontsize=11, margin=0];',
        '  edge [fontname="Times New Roman", fontsize=8.5, color="#555555", '
        'arrowhead=normal, arrowsize=0.75, penwidth=1.1, '
        'labeldistance=1.5, labelfontcolor="#333333", '
        'tailclip=true, headclip=true];',
    ]
    for name, cols in TABLES.items():
        lines.append(f'  "{name}" [label={html_label(name, cols)}];')

    for child, parent, label, dashed in EDGES:
        style = ', style=dashed' if dashed else ""
        lines.append(
            f'  "{child}" -> "{parent}" '
            f'[label="{label}", taillabel="N", headlabel="1", '
            f'labelfontsize=8.5, labeldistance=1.6{style}];')
    lines.append("}")
    return "\n".join(lines)


def main():
    dot_path = os.path.join(OUT, "er_diagram.dot")
    with open(dot_path, "w") as f:
        f.write(build_dot())
    png = os.path.join(OUT, "fig_er.png")
    subprocess.run(["dot", "-Tpng", "-Gdpi=190", dot_path, "-o", png],
                   check=True)
    print("wrote", png)


if __name__ == "__main__":
    main()
