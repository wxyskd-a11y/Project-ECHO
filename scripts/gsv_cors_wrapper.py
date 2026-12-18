"""Run an unmodified GPT-SoVITS api_v2 with ECHO browser access."""
import argparse
import inspect
import os
import sys

import uvicorn
from starlette.middleware.cors import CORSMiddleware


def add_echo_cors(app, extra_origins=()):
    options = {}
    # Newer Starlette rejects private-network requests before returning a response.
    if "allow_private_network" in inspect.signature(CORSMiddleware).parameters:
        options["allow_private_network"] = True
    app.add_middleware(
        CORSMiddleware,
        allow_origins=[
            "https://project-echo-254.pages.dev",
            "http://127.0.0.1:8080",
            "http://localhost:8080",
            *extra_origins,
        ],
        allow_origin_regex=(
            r"^https?://(127\.0\.0\.1|localhost)(:\d+)?$"
            r"|^https://[a-z0-9-]+\.project-echo-254\.pages\.dev$"
        ),
        allow_credentials=False,
        allow_methods=["GET", "POST", "OPTIONS"],
        allow_headers=["Content-Type", "Authorization"],
        **options,
    )

    @app.middleware("http")
    async def private_network(request, call_next):
        response = await call_next(request)
        if request.method == "OPTIONS":
            header = "Access-Control-Allow-Private-Network"
            if (request.headers.get("Access-Control-Request-Private-Network") == "true"
                    and response.status_code < 300
                    and "Access-Control-Allow-Origin" in response.headers):
                response.headers[header] = "true"
            elif header in response.headers:
                del response.headers[header]
        return response


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("--gsv-dir", default=os.getcwd())
    parser.add_argument("--allow-origin", action="append", default=[])
    parser.add_argument("-a", default="127.0.0.1", choices=("127.0.0.1", "localhost", "::1"))
    parser.add_argument("-p", type=int, default=9880)
    parser.add_argument("-c", default="GPT_SoVITS/configs/tts_infer.yaml")
    args = parser.parse_args()
    os.chdir(args.gsv_dir)
    sys.path.insert(0, os.getcwd())
    sys.argv = ["api_v2.py", "-a", args.a, "-p", str(args.p), "-c", args.c]
    import api_v2

    add_echo_cors(api_v2.APP, args.allow_origin)
    uvicorn.run(app=api_v2.APP, host=args.a, port=args.p, workers=1)


if __name__ == "__main__":
    main()
