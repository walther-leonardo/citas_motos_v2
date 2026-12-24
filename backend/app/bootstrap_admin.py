import getpass
import re

from sqlalchemy import text

from app.database import get_engine
from app.security import hash_password


def main() -> None:
    with get_engine().connect() as connection:
        existing_users = connection.execute(
            text("SELECT COUNT(*) FROM app_users")
        ).scalar_one()
    if int(existing_users) > 0:
        raise SystemExit(
            "Bootstrap stopped: app_users is not empty. Use authenticated user administration."
        )

    username = input("Superadmin username: ").strip().lower()
    if not re.fullmatch(r"[a-z0-9._-]{3,80}", username):
        raise SystemExit(
            "Username must be 3-80 characters: lowercase letters, numbers, '.', '_' or '-'."
        )

    display_name = input("Superadmin display name: ").strip()
    if not display_name:
        raise SystemExit("Display name cannot be empty.")

    password = getpass.getpass("Choose the initial password (12+ characters): ")
    confirmation = getpass.getpass("Repeat password: ")
    if len(password) < 12:
        raise SystemExit("Password must contain at least 12 characters.")
    if password != confirmation:
        raise SystemExit("Passwords do not match.")

    with get_engine().begin() as connection:
        current_count = connection.execute(
            text("SELECT COUNT(*) FROM app_users")
        ).scalar_one()
        if int(current_count) > 0:
            raise SystemExit(
                "Bootstrap stopped: another user was created while this command was running."
            )

        role = connection.execute(
            text("SELECT id FROM roles WHERE name = 'superadmin'")
        ).mappings().first()
        if role is None:
            raise SystemExit("The superadmin role is missing. Apply the initial schema first.")

        connection.execute(
            text(
                """
                INSERT INTO app_users (
                    username, display_name, password_hash, role_id,
                    must_change_password, can_export, is_active
                )
                VALUES (
                    :username, :display_name, :password_hash, :role_id,
                    FALSE, TRUE, TRUE
                )
                """
            ),
            {
                "username": username,
                "display_name": display_name,
                "password_hash": hash_password(password),
                "role_id": role["id"],
            },
        )

    print(f"Created the initial superadministrator account '{username}'.")


if __name__ == "__main__":
    main()
