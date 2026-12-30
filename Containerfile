FROM scratch
COPY dist/hagel /hagel
COPY licenses /licenses
ENV HAGEL_LISTEN=0.0.0.0
EXPOSE 8080
USER 65532
ENTRYPOINT ["/hagel"]
