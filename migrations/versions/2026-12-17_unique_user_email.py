"""Enforce unique accounts across API replicas."""
from alembic import op

revision = "afa691042ce7"
down_revision = "e21ef8d9ab74"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_unique_constraint("users_email_key", "users", ["email"])


def downgrade() -> None:
    op.drop_constraint("users_email_key", "users", type_="unique")
