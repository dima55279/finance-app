from functools import lru_cache

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy import URL


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore", hide_input_in_errors=True)

    postgres_host: str = "127.0.0.1"
    postgres_port: int = 5432
    postgres_user: str = "finance"
    postgres_db: str = "finance_app"
    postgres_password: SecretStr = Field(min_length=1)
    jwt_secret: SecretStr = Field(min_length=32)
    cors_origins: str = ""
    pool_size: int = Field(default=4, ge=1)
    max_overflow: int = Field(default=2, ge=0)

    @property
    def database_url(self) -> URL:
        return URL.create(
            "postgresql+asyncpg",
            username=self.postgres_user,
            password=self.postgres_password.get_secret_value(),
            host=self.postgres_host,
            port=self.postgres_port,
            database=self.postgres_db,
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()
