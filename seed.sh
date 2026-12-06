
#!/bin/bash

set -euo pipefail

BASE_URL="${ADAPTIVEOPS_SEED_URL:-http://localhost:3002/api}"

declare -A CATEGORY_IDS

# Create categories
categories=(
  "Electronics|Electronic devices and gadgets|electronics"
  "Computers|Laptops and computer accessories|computers"
  "Smartphones|Mobile phones and accessories|smartphones"
  "Audio|Headphones and audio equipment|audio"
  "Gaming|Gaming consoles and accessories|gaming"
  "Fashion|Clothing and fashion accessories|fashion"
  "Home Appliances|Appliances for everyday use|home-appliances"
  "Sports|Sports equipment and accessories|sports"
  "Books|Books and educational materials|books"
  "Accessories|Everyday tech accessories|accessories"
)

echo "Creating categories..."

for item in "${categories[@]}"; do
  IFS='|' read -r name description slug <<< "$item"

  response=$(curl -fsS --connect-timeout 5 --max-time 15 -X POST "$BASE_URL/categories" \
    -H "Content-Type: application/json" \
    -d "{\"name\":\"$name\",\"description\":\"$description\",\"slug\":\"$slug\"}")

  id=$(echo "$response" | jq -r '._id // .category._id // empty')

  if [ -z "$id" ]; then
    echo "Failed to create category: $name"
    echo "$response"
    exit 1
  fi

  CATEGORY_IDS["$slug"]="$id"
  echo "Created: $name ($id)"
done

# Create products
create_product() {
  local name="$1"
  local description="$2"
  local price="$3"
  local slug="$4"
  local brand="$5"
  local stock="$6"
  local sku="$7"

  local category_id="${CATEGORY_IDS[$slug]}"

  response=$(curl -fsS --connect-timeout 5 --max-time 15 -X POST "$BASE_URL/products" \
    -H "Content-Type: application/json" \
    -d "{
      \"name\":\"$name\",
      \"description\":\"$description\",
      \"price\":$price,
      \"category\":\"$category_id\",
      \"brand\":\"$brand\",
      \"inventory\":{\"stock\":$stock,\"sku\":\"$sku\"}
    }")

  echo "Added product: $name"
}

echo ""
echo "Creating products..."

# Computers
create_product "Dell XPS 15" "Premium performance laptop" 1499 computers Dell 20 LAP-001
create_product "MacBook Air M3" "Lightweight Apple laptop" 1199 computers Apple 15 LAP-002
create_product "Lenovo ThinkPad" "Business productivity laptop" 999 computers Lenovo 12 LAP-003

# Smartphones
create_product "iPhone 16" "Apple smartphone" 899 smartphones Apple 25 PHN-001
create_product "Samsung S25" "Samsung flagship smartphone" 999 smartphones Samsung 18 PHN-002
create_product "Google Pixel 9" "Google Android smartphone" 799 smartphones Google 10 PHN-003

# Audio
create_product "Sony WH-1000XM5" "Wireless noise cancelling headphones" 349 audio Sony 30 AUD-001
create_product "AirPods Pro 2" "Wireless Apple earbuds" 249 audio Apple 40 AUD-002
create_product "JBL Flip 6" "Portable Bluetooth speaker" 129 audio JBL 22 AUD-003

# Gaming
create_product "PlayStation 5" "Sony gaming console" 499 gaming Sony 14 GAM-001
create_product "Xbox Series X" "Microsoft gaming console" 499 gaming Microsoft 12 GAM-002
create_product "Logitech G502" "Gaming mouse" 79 gaming Logitech 35 GAM-003

# Electronics
create_product "Samsung 4K Monitor" "27-inch UHD monitor" 329 electronics Samsung 16 ELE-001
create_product "Apple iPad Air" "Apple tablet" 599 electronics Apple 20 ELE-002
create_product "Samsung Smart TV" "55-inch 4K smart television" 699 electronics Samsung 8 ELE-003

# Fashion
create_product "Nike Air Max" "Casual sports shoes" 130 fashion Nike 25 FAS-001
create_product "Adidas Hoodie" "Comfortable cotton hoodie" 65 fashion Adidas 30 FAS-002
create_product "Levi's Jeans" "Classic denim jeans" 75 fashion Levis 18 FAS-003

# Home Appliances
create_product "Philips Air Fryer" "Digital air fryer" 150 home-appliances Philips 12 HOM-001
create_product "Dyson Vacuum" "Cordless vacuum cleaner" 499 home-appliances Dyson 7 HOM-002
create_product "Coffee Machine" "Automatic espresso machine" 299 home-appliances DeLonghi 9 HOM-003

# Sports
create_product "Yoga Mat" "Non-slip exercise mat" 35 sports Fitness 40 SPO-001
create_product "Dumbbell Set" "Adjustable dumbbell set" 120 sports Fitness 15 SPO-002
create_product "Football" "Professional training football" 25 sports Adidas 30 SPO-003

# Books
create_product "Clean Code" "Software craftsmanship book" 35 books PrenticeHall 20 BOO-001
create_product "Design Patterns" "Reusable object-oriented software" 45 books AddisonWesley 15 BOO-002
create_product "The Pragmatic Programmer" "Programming and career guide" 40 books AddisonWesley 18 BOO-003

# Accessories
create_product "Anker Power Bank" "20000mAh portable charger" 49 accessories Anker 35 ACC-001
create_product "USB-C Hub" "Multiport USB-C adapter" 39 accessories Ugreen 28 ACC-002
create_product "Wireless Charger" "Fast wireless charging pad" 29 accessories Anker 32 ACC-003

echo ""
echo "Seeding completed!"
