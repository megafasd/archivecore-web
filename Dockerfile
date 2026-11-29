# --- build: Flutter web ---
FROM ghcr.io/cirruslabs/flutter:3.41.5 AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
# The browser calls the Business Layer directly, so its public URL is baked in at build time.
ARG API_BASE=http://localhost:3000/rag/v1
RUN flutter build web --release --dart-define=API_BASE=${API_BASE}

# --- serve: nginx ---
FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
