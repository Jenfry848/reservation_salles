#!/usr/bin/env python3
"""
Chargement des fichiers CSV dans Oracle.
Les réservations invalides sont conservées dans REJET_RESERVATION.
"""

from __future__ import annotations

import argparse
import csv
import os
import sys
from collections import Counter
from datetime import datetime
from decimal import Decimal
from pathlib import Path

import oracledb


# ============================================================
# 1. CONFIGURATION DES CHEMINS
# ============================================================

# Racine du projet : 1-oracle-mysql
PROJECT_ROOT = Path(__file__).resolve().parents[2]

# Dossier de traçabilité des rejets
REJECT_DIR = Path(__file__).resolve().parents[1] / "data_rejets"

DATE_FORMATS = (
    "%Y-%m-%d %H:%M:%S",
    "%Y-%m-%d",
)


# ============================================================
# 2. FONCTIONS UTILITAIRES
# ============================================================

def parse_date(value: str, field: str) -> datetime:
    """Convertit une date CSV en objet datetime."""
    value = (value or "").strip()

    for fmt in DATE_FORMATS:
        try:
            return datetime.strptime(value, fmt)
        except ValueError:
            continue

    raise ValueError(f"Date invalide pour {field} : {value!r}")


def read_csv(path: Path) -> list[dict[str, str]]:
    """Lit un fichier CSV en gérant le BOM UTF-8."""
    with path.open("r", encoding="utf-8-sig", newline="") as file:
        return list(csv.DictReader(file))


def write_csv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    """Écrit un fichier CSV de traçabilité."""
    path.parent.mkdir(parents=True, exist_ok=True)

    with path.open("w", encoding="utf-8-sig", newline="") as file:
        writer = csv.DictWriter(
            file,
            fieldnames=fieldnames,
            extrasaction="ignore"
        )
        writer.writeheader()
        writer.writerows(rows)


def chunks(rows: list[tuple], size: int = 2000):
    """Découpe les données en lots."""
    for start in range(0, len(rows), size):
        yield rows[start:start + size]


def executemany(cursor, sql: str, rows: list[tuple]) -> None:
    """Exécute les insertions par lots."""
    for batch in chunks(rows):
        cursor.executemany(sql, batch)


def get_required_files(data_dir: Path) -> list[Path]:
    """Vérifie la présence des quatre fichiers CSV."""
    filenames = [
        "salles.csv",
        "adherents.csv",
        "cours.csv",
        "reservations.csv",
    ]

    missing = [
        filename
        for filename in filenames
        if not (data_dir / filename).is_file()
    ]

    if missing:
        raise FileNotFoundError(
            f"Fichiers CSV manquants dans {data_dir} : "
            + ", ".join(missing)
        )

    return [data_dir / filename for filename in filenames]


# ============================================================
# 3. VALIDATION DES RÉSERVATIONS
# ============================================================

def validate_reservations(
    reservations: list[dict[str, str]],
    cours_by_id: dict[int, dict[str, str]],
    adherent_ids: set[int],
):
    """Sépare les réservations valides et rejetées."""

    valid_reservations = []
    rejected_reservations = []
    reason_counts = Counter()

    for row in reservations:
        reasons = []

        course_id = int(row["id_cours"])
        adherent_id = int(row["id_adherent"])

        amount = Decimal(row["montant"].strip())
        operation_date = parse_date(
            row["date_reservation"],
            "date_reservation"
        )

        course = cours_by_id.get(course_id)

        if course is None:
            reasons.append("COURS_INEXISTANT")
        else:
            course_start = parse_date(course["debut"], "debut")

            if amount < 0:
                reasons.append("MONTANT_NEGATIF")

            if operation_date > course_start:
                reasons.append("DATE_APRES_DEBUT")

        if adherent_id not in adherent_ids:
            reasons.append("ADHERENT_INEXISTANT")

        if reasons:
            reason_counts.update(reasons)

            rejected_reservations.append({
                **row,
                "motif_rejet": ";".join(reasons)
            })
        else:
            valid_reservations.append(row)

    return valid_reservations, rejected_reservations, reason_counts


# ============================================================
# 4. CHARGEMENT ORACLE
# ============================================================

def load_into_oracle(
    salles,
    adherents,
    cours,
    valid_reservations,
    rejected_reservations,
    category_ids,
    reset: bool,
):
    """Insère les données dans les sept tables Oracle."""

    user = os.getenv("ORACLE_USER", "club_sport")
    password = os.getenv("ORACLE_PASSWORD")
    dsn = os.getenv("ORACLE_DSN", "localhost:1521/FREEPDB1")

    if not password:
        raise RuntimeError(
            "La variable ORACLE_PASSWORD doit être définie."
        )

    conn = oracledb.connect(
        user=user,
        password=password,
        dsn=dsn
    )

    table_names = [
        "SALLE",
        "CATEGORIE_COURS",
        "ADHERENT",
        "GROUPE_RESERVATION",
        "COURS",
        "RESERVATION",
        "REJET_RESERVATION",
    ]

    try:
        cur = conn.cursor()

        cur.execute("""
            SELECT table_name
            FROM user_tables
            WHERE table_name IN (
                'SALLE',
                'CATEGORIE_COURS',
                'ADHERENT',
                'GROUPE_RESERVATION',
                'COURS',
                'RESERVATION',
                'REJET_RESERVATION'
            )
        """)

        found = {row[0] for row in cur.fetchall()}

        if found != set(table_names):
            missing = sorted(set(table_names) - found)
            raise RuntimeError(
                "Schéma incomplet. Tables manquantes : "
                + ", ".join(missing)
            )

        populated = []

        for table in table_names:
            cur.execute(f"SELECT COUNT(*) FROM {table}")

            if cur.fetchone()[0] > 0:
                populated.append(table)

        if populated and not reset:
            raise RuntimeError(
                "Certaines tables contiennent déjà des données : "
                + ", ".join(populated)
                + ". Utilisez --reset uniquement si vous acceptez "
                  "de vider les données existantes."
            )

        if reset:
            delete_order = [
                "REJET_RESERVATION",
                "RESERVATION",
                "COURS",
                "GROUPE_RESERVATION",
                "ADHERENT",
                "CATEGORIE_COURS",
                "SALLE",
            ]

            for table in delete_order:
                cur.execute(f"DELETE FROM {table}")

        # SALLE
        salle_rows = [
            (
                int(row["id_salle"]),
                row["nom"],
                row["ville"],
                row["role"],
            )
            for row in salles
        ]

        executemany(
            cur,
            """
            INSERT INTO SALLE (id_salle, nom, ville, role)
            VALUES (:1, :2, :3, :4)
            """,
            salle_rows
        )

        # CATEGORIE_COURS
        category_rows = [
            (category_ids[name], name)
            for name in sorted(category_ids)
        ]

        executemany(
            cur,
            """
            INSERT INTO CATEGORIE_COURS (id_categorie, libelle)
            VALUES (:1, :2)
            """,
            category_rows
        )

        # ADHERENT
        adherent_rows = [
            (
                int(row["id_adherent"]),
                row["nom"],
                row["prenom"],
                row.get("email") or None,
                str(row["telephone"]),
                row["ville"],
                parse_date(row["date_inscription"], "date_inscription"),
                int(row["id_salle"]),
            )
            for row in adherents
        ]

        executemany(
            cur,
            """
            INSERT INTO ADHERENT (
                id_adherent, nom, prenom, email, telephone,
                ville, date_inscription, id_salle
            )
            VALUES (:1, :2, :3, :4, :5, :6, :7, :8)
            """,
            adherent_rows
        )

        # GROUPE_RESERVATION
        group_ids = sorted({
            (row.get("id_groupe") or "").strip()
            for row in valid_reservations
            if (row.get("id_groupe") or "").strip()
        })

        executemany(
            cur,
            """
            INSERT INTO GROUPE_RESERVATION (id_groupe)
            VALUES (:1)
            """,
            [(group_id,) for group_id in group_ids]
        )

        # COURS
        course_rows = []

        for row in cours:
            category = row["categorie"].strip()

            course_rows.append((
                int(row["id_cours"]),
                row["libelle"],
                parse_date(row["debut"], "debut"),
                int(row["duree_minutes"]),
                int(row["capacite"]),
                Decimal(row["prix_unitaire"]),
                category_ids[category],
                int(row["id_salle"]),
            ))

        executemany(
            cur,
            """
            INSERT INTO COURS (
                id_cours, libelle, debut, duree_minutes,
                capacite, prix_unitaire, id_categorie, id_salle
            )
            VALUES (:1, :2, :3, :4, :5, :6, :7, :8)
            """,
            course_rows
        )

        # RESERVATION : opérations valides uniquement
        reservation_rows = []

        for row in valid_reservations:
            group_id = (row.get("id_groupe") or "").strip() or None

            reservation_rows.append((
                int(row["id_reservation"]),
                parse_date(row["date_reservation"], "date_reservation"),
                int(row["nb_places"]),
                Decimal(row["montant"]),
                row["statut"].strip(),
                group_id,
                int(row["id_cours"]),
                int(row["id_adherent"]),
            ))

        executemany(
            cur,
            """
            INSERT INTO RESERVATION (
                id_reservation, date_reservation, nb_places,
                montant, statut, id_groupe, id_cours, id_adherent
            )
            VALUES (:1, :2, :3, :4, :5, :6, :7, :8)
            """,
            reservation_rows
        )

        # REJET_RESERVATION : opérations invalides
        rejected_rows = []

        for row in rejected_reservations:
            group_id = (row.get("id_groupe") or "").strip() or None

            rejected_rows.append((
                int(row["id_reservation"]),
                int(row["id_adherent"]),
                int(row["id_cours"]),
                parse_date(row["date_reservation"], "date_reservation"),
                int(row["nb_places"]),
                Decimal(row["montant"]),
                row["statut"].strip(),
                group_id,
                row["motif_rejet"],
            ))

        executemany(
            cur,
            """
            INSERT INTO REJET_RESERVATION (
                id_reservation, id_adherent, id_cours,
                date_reservation, nb_places, montant,
                statut, id_groupe, motif_rejet
            )
            VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9)
            """,
            rejected_rows
        )

        conn.commit()

        print("\nChargement terminé avec succès.")

        for table in table_names:
            cur.execute(f"SELECT COUNT(*) FROM {table}")
            print(f"{table} : {cur.fetchone()[0]} lignes")

        print(f"Groupes distincts chargés : {len(group_ids)}")

    except Exception:
        conn.rollback()
        raise

    finally:
        conn.close()


# ============================================================
# 5. PROGRAMME PRINCIPAL
# ============================================================

def main() -> int:

    parser = argparse.ArgumentParser(
        description="Chargement des CSV dans Oracle."
    )

    parser.add_argument(
        "--data-dir",
        type=Path,
        default=PROJECT_ROOT / "data",
        help="Dossier contenant les fichiers CSV (par défaut : data/)"
    )

    parser.add_argument(
        "--reset",
        action="store_true",
        help="Vide les sept tables avant le chargement."
    )

    args = parser.parse_args()
    data_dir = args.data_dir.resolve()

    print(f"Dossier des données : {data_dir}")

    files = get_required_files(data_dir)

    salles = read_csv(files[0])
    adherents = read_csv(files[1])
    cours = read_csv(files[2])
    reservations = read_csv(files[3])

    if not reservations:
        raise RuntimeError("Le fichier reservations.csv est vide.")

    adherent_ids = {
        int(row["id_adherent"])
        for row in adherents
    }

    cours_by_id = {
        int(row["id_cours"]): row
        for row in cours
    }

    categories = sorted({
        row["categorie"].strip()
        for row in cours
        if row.get("categorie", "").strip()
    })

    category_ids = {
        name: index + 1
        for index, name in enumerate(categories)
    }

    (
        valid_reservations,
        rejected_reservations,
        reason_counts
    ) = validate_reservations(
        reservations,
        cours_by_id,
        adherent_ids
    )

    # Exports de traçabilité
    write_csv(
        REJECT_DIR / "reservations_rejetees.csv",
        rejected_reservations,
        list(reservations[0].keys()) + ["motif_rejet"]
    )

    write_csv(
        REJECT_DIR / "correspondance_categories.csv",
        [
            {
                "id_categorie": category_ids[name],
                "libelle": name,
            }
            for name in categories
        ],
        ["id_categorie", "libelle"]
    )

    print("\n========== BILAN DU CONTRÔLE ==========")
    print(f"Salles : {len(salles)}")
    print(f"Adhérents : {len(adherents)}")
    print(f"Cours : {len(cours)}")
    print(f"Réservations lues : {len(reservations)}")
    print(f"Réservations valides : {len(valid_reservations)}")
    print(f"Réservations rejetées : {len(rejected_reservations)}")

    print("\nDétail des motifs de rejet :")

    for reason, count in sorted(reason_counts.items()):
        print(f"- {reason} : {count}")

    load_into_oracle(
        salles=salles,
        adherents=adherents,
        cours=cours,
        valid_reservations=valid_reservations,
        rejected_reservations=rejected_reservations,
        category_ids=category_ids,
        reset=args.reset,
    )

    print("\nFichiers de traçabilité générés dans :")
    print(REJECT_DIR)

    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"\nERREUR : {exc}", file=sys.stderr)
        raise SystemExit(1)