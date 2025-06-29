FROM racket/racket:8.16

# Set the working directory in the container
WORKDIR /usr/src/app

# Copy only the files needed for package installation
COPY ./info.rkt ./

# Update and install packages in one layer
RUN raco pkg update -a && \
    raco pkg install --auto --no-docs

# Copy the rest of the application
COPY . .

# Run cli.rkt when the container launches
CMD ["racket", "./src/cli.rkt"]
