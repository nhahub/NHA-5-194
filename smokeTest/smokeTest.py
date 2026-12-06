import requests
import json
import sys
import random
import os

mainURL = os.environ.get("ADAPTIVEOPS_TEST_URL", "http://localhost:8888").rstrip("/")

failures = []
randomNum = random.randint(100, 10000)
email1 = f"test{randomNum}@gmail.com"
password1 = f"ana{randomNum}"
email2 = f"test2{randomNum}@gmail.com"
password2 = f"Ana{randomNum}"

def check(name, ok):
    print(("PASS: " if ok else "FAIL: ") + name)
    if not ok:
        failures.append(name)

registerData = json.loads('{"firstName":"asdad","lastName":"asdda","email":"","password":"","phone":""}')
def register(email, password):
    registerData["email"] = email
    registerData["password"] = password
    response = requests.post(f"{mainURL}/api/auth/register", json=registerData, timeout=15)
    return response

def login(email, password):
    response = requests.post(f"{mainURL}/api/auth/login", json={"email": email, "password": password}, timeout=15)
    return response

def get_product_search_match(item):
    response = requests.get(f"{mainURL}/api/products", params={'search': item}, timeout=15)
    return(response)

def addCart(userID, productID, quantity):
    response = requests.post(f"{mainURL}/api/cart/{userID}/items", json={"productId": productID, "quantity": quantity}, timeout=15)
    return response

def checkCart(userID):
    response = requests.get(f"{mainURL}/api/cart/{userID}", timeout=15)
    return response

orderData = json.loads('{"userId":"","shippingAddress":{"firstName":"abdo","lastName":"ahmed","street":"adas","city":"asdad","state":"CA","zipCode":"654","country":"US","phone":"013245987"},"billingAddress":{"firstName":"abdo","lastName":"ahmed","street":"adas","city":"asdad","state":"CA","zipCode":"654","country":"US","phone":"013245987"},"paymentMethod":"credit_card","shippingMethod":"standard","customerNotes":""}')
def createOrder(userID):
    orderData["userId"] = userID
    response = requests.post(f"{mainURL}/api/orders", json=orderData, timeout=15)
    return response

paymentData = json.loads('{"orderId":"","paymentMethod":"credit_card","paymentDetails":{"cardNumber":"**** **** **** 1234","expiryDate":"12/25"}}')
def payment(orderID):
    paymentData["orderId"] = orderID
    response = requests.post(f"{mainURL}/api/payments/process", json=paymentData, timeout=15)
    return response



# R1
validRegister = register(email1, password1)
check("R1: register new user and password not returned", validRegister.status_code == 201 and json.loads(validRegister.text)["token"] is not None and json.loads(validRegister.text)["user"]["_id"] is not None and password1 not in validRegister.text)

# R2
duplicatedRegister = register(email1, password1)
check("R2: Duplicate email rejected", duplicatedRegister.status_code == 400 and json.loads(duplicatedRegister.text)["message"] == "User already exists")

# S1
searchMatch = get_product_search_match("anker")
try:
    productID_1 = json.loads(searchMatch.text)["products"][0]["_id"]
except(ValueError, KeyError, IndexError, TypeError):
    productID_1 = None
if not productID_1:
    print("no product ID 1")
    sys.exit(1)
# print(productID_1)
check("S1: Search Match", searchMatch.status_code == 200 and json.loads(searchMatch.text)["total"] != 0 and "anker" in searchMatch.text.lower())

# S2
searchNoMatch = get_product_search_match("aksdfasdfasdfasfder")
check("S2: Search No Match", searchNoMatch.status_code == 200 and json.loads(searchNoMatch.text)["total"] == 0)

# S3
loginValid = login(email1, password1)
try:
    userID_1 = json.loads(loginValid.text)["user"]["_id"]
except(ValueError, KeyError, IndexError, TypeError):
    userID_1 = None
if not userID_1:
    print("no user ID 1")
    sys.exit(1)
# print(userID_1)
# print(json.loads(loginValid.text))
check("S3: Login works", loginValid.status_code == 200 and json.loads(loginValid.text)["token"])

# S4
loginNotValid = login(email1, "wrongPass")
# print(json.loads(loginNotValid.text))
check("S4: wrong password rejected", loginNotValid.status_code == 400 and json.loads(loginNotValid.text)["message"] == "Invalid credentials")

# S5
validCartAdding = addCart(userID_1, productID_1, 1)
# print(json.loads(validCartAdding.text))
check("S5.1: adding to cart works", validCartAdding.status_code == 200 and productID_1 in validCartAdding.text)

cart = checkCart(userID_1)
# print(json.loads(cart.text))
check("S5.2: cart keeps item", cart.status_code == 200 and productID_1 in cart.text)

# S6
register(email2, password2)
try:
    userID_2 = json.loads(login(email2, password2).text)["user"]["_id"]
except(ValueError, KeyError, IndexError, TypeError):
    userID_2 = None
if not userID_2:
    print("no user ID 2")
    sys.exit(1)

try:
    productID_2 = json.loads(get_product_search_match("google").text)["products"][0]["_id"]
except(ValueError, KeyError, IndexError, TypeError):
    productID_2 = None
if not productID_2 or productID_2 == productID_1:
    print("Missing or non-distinct product ID 2")
    sys.exit(1)
secondCartAdding = addCart(userID_2, productID_2, 1)
cart2 = checkCart(userID_2)
# print(json.loads(cart2.text))
check("S6: carts are separate", userID_1 != userID_2 and secondCartAdding.status_code == 200 and cart2.status_code == 200 and productID_2 in cart2.text and productID_1 not in cart2.text)

# S7
order = createOrder(userID_1)
try:
    orderID = json.loads(order.text)["order"]["_id"]
except(ValueError, KeyError, IndexError, TypeError):
    orderID = None
if not orderID:
    print("no order id")
    sys.exit(1)
# print(orderID)
check("S7: order created", order.status_code == 201 and json.loads(order.text)["message"] == "Order created successfully")

# S8
validPayment = payment(orderID)
check("S8: payment accepted", validPayment.status_code == 200 and json.loads(validPayment.text)["transactionId"] is not None)

# S9
failedPayment = payment(orderID + "ad")
check("S9: failed payment", failedPayment.status_code == 500 and json.loads(failedPayment.text)["message"] == "Server error")

# S10
duplicatedPayment = payment(orderID)
check("S10: duplicate payment rejected", duplicatedPayment.status_code == 400 and json.loads(duplicatedPayment.text)["message"] == "Order already paid")



sys.exit(1 if failures else 0)


