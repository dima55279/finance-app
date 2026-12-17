"""
Файл jwt_handler содержит функции для создания и верификации JWT токенов.
"""
import time
import jwt
from jwt.exceptions import InvalidTokenError
from fastapi import HTTPException, status

from app.settings import get_settings

# Функция для создания JWT токена доступа
def create_access_token(user: str) -> str:
    # Формирование payload токена с идентификатором пользователя и временем истечения (1 час)
    payload = {"user": user, "expires": time.time() + 3600}
    
    # Кодирование токена с использованием секретного ключа и алгоритма HS256
    token = jwt.encode(payload, get_settings().jwt_secret.get_secret_value(), algorithm="HS256")
    
    return token

# Функция для верификации JWT токена доступа
def verify_access_token(token: str) -> dict:
    try:
        # Декодирование токена с проверкой подписи
        data = jwt.decode(token, get_settings().jwt_secret.get_secret_value(), algorithms=["HS256"])
        
        # Получение времени истечения токена
        expire = data.get("expires")
        
        # Проверка наличия поля expires в токене
        if expire is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No access token supplied",
            )
        
        # Проверка срока действия токена
        if time.time() > expire:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN, detail="Token expired!"
            )
        
        # Возврат данных из токена при успешной верификации
        return data
    except InvalidTokenError:
        # Обработка невалидного токена
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid token"
        )