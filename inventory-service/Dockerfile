FROM golang:1.26-alpine AS build

WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY main.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/inventory-service .

FROM gcr.io/distroless/static-debian12:nonroot

COPY --from=build /out/inventory-service /inventory-service

USER 65532:65532

EXPOSE 8081

HEALTHCHECK --interval=10s --timeout=4s --start-period=5s --retries=5 \
  CMD ["/inventory-service", "-healthcheck"]

ENTRYPOINT ["/inventory-service"]
