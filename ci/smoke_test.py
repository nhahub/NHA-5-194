import argparse
import json
import sys
import time
from urllib.request import urlopen


def get_response(base_url, path):
    url = base_url.rstrip("/") + path

    with urlopen(url, timeout=4) as response:
        if response.status != 200:
            raise ValueError(
                f"Expected HTTP 200, received {response.status}"
            )

        return response.read().decode("utf-8")


def check_frontend(base_url):
    body = get_response(base_url, "/")

    if "<html" not in body.lower():
        raise ValueError("Expected an HTML page")


def check_health(base_url, path):
    body = get_response(base_url, path)
    data = json.loads(body)

    if data.get("status") != "OK":
        raise ValueError("Service health status is not OK")


def check_products(base_url):
    body = get_response(base_url, "/api/products")
    data = json.loads(body)

    if not isinstance(data.get("products"), list):
        raise ValueError("Invalid product list")

    if not isinstance(data.get("total"), int):
        raise ValueError("Invalid product count")


def check_categories(base_url):
    body = get_response(base_url, "/api/categories")
    data = json.loads(body)

    if not isinstance(data, list):
        raise ValueError("Invalid category list")


def main():
    parser = argparse.ArgumentParser(
        description="AdaptiveOps automated smoke tests"
    )

    parser.add_argument("base_url")

    parser.add_argument(
        "--ci-health",
        action="store_true",
        help="Check the CI gateway's individual health routes",
    )

    args = parser.parse_args()

    tests = [
        ("Frontend accessibility",
         lambda: check_frontend(args.base_url)),
    ]

    if args.ci_health:
        for service in ["user", "product", "cart", "order"]:
            tests.append((
                f"{service.capitalize()} service health",
                lambda service=service: check_health(
                    args.base_url, f"/health/{service}"
                ),
            ))

    tests.extend([
        ("Product API",
         lambda: check_products(args.base_url)),

        ("Categories API",
         lambda: check_categories(args.base_url)),
    ])

    print("===== ADAPTIVEOPS SMOKE TESTS =====")
    print(f"Target: {args.base_url}")

    deadline = time.monotonic() + 90

    passed = 0
    failed = 0

    for name, test in tests:
        while True:
            try:
                test()
                print(f"[PASS] {name}")
                passed += 1
                break

            except Exception as error:
                if time.monotonic() >= deadline:
                    print(f"[FAIL] {name}: {error}")
                    failed += 1
                    break

                time.sleep(3)

    print("\n===== TEST SUMMARY =====")
    print(f"Total:  {len(tests)}")
    print(f"Passed: {passed}")
    print(f"Failed: {failed}")

    if failed:
        print("Smoke testing failed")
        sys.exit(1)

    print("All smoke tests passed")
    sys.exit(0)


if __name__ == "__main__":
    main()
