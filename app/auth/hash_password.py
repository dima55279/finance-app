import bcrypt


class HashPassword:
    def create_hash(self, password: str) -> str:
        # Keep the byte limit used by existing bcrypt hashes.
        return bcrypt.hashpw(password.encode()[:72], bcrypt.gensalt(rounds=12)).decode()

    def verify_hash(self, plain_password: str, hashed_password: str) -> bool:
        return bcrypt.checkpw(plain_password.encode()[:72], hashed_password.encode())
