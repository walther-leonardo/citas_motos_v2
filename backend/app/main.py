from fastapi import FastAPI

app = FastAPI(
    title="Citas Motos API",
    version="2.0.0",
    description="API interna para la gestión de citas de motos.",
)


@app.get("/health", tags=["health"])
def health_check() -> dict[str, str]:
    return {"status": "ok"}
