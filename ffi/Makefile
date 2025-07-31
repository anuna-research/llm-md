# LLM-MD Goblins FFI Library Build Configuration

# Project settings
PROJECT_NAME = goblins-ffi
VERSION = 0.1.0
SO_VERSION = 0

# Directories
SRC_DIR = src
INCLUDE_DIR = .
BUILD_DIR = build
DIST_DIR = dist

# Compiler settings
CC = gcc
CFLAGS = -Wall -Wextra -O2 -fPIC -std=c99
CPPFLAGS = -I$(INCLUDE_DIR) $(shell pkg-config --cflags guile-3.0)
LDFLAGS = -shared -Wl,-soname,lib$(PROJECT_NAME).so.$(SO_VERSION)
LIBS = $(shell pkg-config --libs guile-3.0)

# Source files
SOURCES = $(wildcard $(SRC_DIR)/*.c)
OBJECTS = $(SOURCES:$(SRC_DIR)/%.c=$(BUILD_DIR)/%.o)
HEADERS = $(wildcard *.h)

# Output files
STATIC_LIB = $(BUILD_DIR)/lib$(PROJECT_NAME).a
SHARED_LIB = $(BUILD_DIR)/lib$(PROJECT_NAME).so.$(VERSION)
SHARED_LIB_LINK = $(BUILD_DIR)/lib$(PROJECT_NAME).so

# Package config file
PKGCONFIG_FILE = $(BUILD_DIR)/$(PROJECT_NAME).pc

# Installation directories
PREFIX ?= /usr/local
LIBDIR = $(PREFIX)/lib
INCLUDEDIR = $(PREFIX)/include
PKGCONFIGDIR = $(LIBDIR)/pkgconfig

# Targets
.PHONY: all clean install uninstall test doc

all: $(SHARED_LIB) $(STATIC_LIB) $(PKGCONFIG_FILE)

# Create build directory
$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# Compile object files
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c $(HEADERS) | $(BUILD_DIR)
	$(CC) $(CFLAGS) $(CPPFLAGS) -c $< -o $@

# Build shared library
$(SHARED_LIB): $(OBJECTS) | $(BUILD_DIR)
	$(CC) $(LDFLAGS) -o $@ $^ $(LIBS)
	ln -sf lib$(PROJECT_NAME).so.$(VERSION) $(SHARED_LIB_LINK)

# Build static library
$(STATIC_LIB): $(OBJECTS) | $(BUILD_DIR)
	ar rcs $@ $^

# Generate pkg-config file
$(PKGCONFIG_FILE): | $(BUILD_DIR)
	@echo "# LLM-MD Goblins FFI Library" > $@
	@echo "prefix=$(PREFIX)" >> $@
	@echo "libdir=\$${prefix}/lib" >> $@
	@echo "includedir=\$${prefix}/include" >> $@
	@echo "" >> $@
	@echo "Name: $(PROJECT_NAME)" >> $@
	@echo "Description: FFI wrapper for Guile Goblins" >> $@
	@echo "Version: $(VERSION)" >> $@
	@echo "Libs: -L\$${libdir} -l$(PROJECT_NAME)" >> $@
	@echo "Cflags: -I\$${includedir}" >> $@
	@echo "Requires: guile-3.0" >> $@

# Install library and headers
install: all
	install -d $(DESTDIR)$(LIBDIR)
	install -d $(DESTDIR)$(INCLUDEDIR)
	install -d $(DESTDIR)$(PKGCONFIGDIR)
	install -m 755 $(SHARED_LIB) $(DESTDIR)$(LIBDIR)/
	ln -sf lib$(PROJECT_NAME).so.$(VERSION) $(DESTDIR)$(LIBDIR)/lib$(PROJECT_NAME).so
	install -m 644 $(STATIC_LIB) $(DESTDIR)$(LIBDIR)/
	install -m 644 *.h $(DESTDIR)$(INCLUDEDIR)/
	install -m 644 $(PKGCONFIG_FILE) $(DESTDIR)$(PKGCONFIGDIR)/

# Uninstall library and headers
uninstall:
	rm -f $(DESTDIR)$(LIBDIR)/lib$(PROJECT_NAME).*
	rm -f $(DESTDIR)$(INCLUDEDIR)/goblins-ffi.h
	rm -f $(DESTDIR)$(PKGCONFIGDIR)/$(PROJECT_NAME).pc

# Clean build artifacts
clean:
	rm -rf $(BUILD_DIR) $(DIST_DIR)

# Run tests
test: all
	@echo "Running FFI tests..."
	cd tests && make test

# Generate documentation
doc:
	doxygen Doxyfile

# Create source distribution
dist: clean
	mkdir -p $(DIST_DIR)
	tar czf $(DIST_DIR)/$(PROJECT_NAME)-$(VERSION).tar.gz \
		--exclude='.git*' \
		--exclude='$(DIST_DIR)' \
		--exclude='$(BUILD_DIR)' \
		.

# Development helpers
debug: CFLAGS += -g -DDEBUG
debug: all

# Check for common issues
check:
	@echo "Checking for Guile development headers..."
	@pkg-config --exists guile-3.0 || (echo "Error: guile-3.0 not found. Install with: sudo apt-get install guile-3.0-dev" && exit 1)
	@echo "Checking for required tools..."
	@which gcc > /dev/null || (echo "Error: gcc not found" && exit 1)
	@which ar > /dev/null || (echo "Error: ar not found" && exit 1)
	@which pkg-config > /dev/null || (echo "Error: pkg-config not found" && exit 1)
	@echo "All dependencies satisfied."

# Help target
help:
	@echo "LLM-MD Goblins FFI Library Build System"
	@echo ""
	@echo "Available targets:"
	@echo "  all       - Build shared and static libraries (default)"
	@echo "  clean     - Remove build artifacts"
	@echo "  install   - Install library and headers"
	@echo "  uninstall - Remove installed files"
	@echo "  test      - Run test suite"
	@echo "  doc       - Generate documentation"
	@echo "  dist      - Create source distribution"
	@echo "  debug     - Build with debug symbols"
	@echo "  check     - Check for required dependencies"
	@echo "  help      - Show this help message"
	@echo ""
	@echo "Configuration:"
	@echo "  PREFIX    - Installation prefix (default: /usr/local)"
	@echo "  CC        - C compiler (default: gcc)"
	@echo "  CFLAGS    - Additional compiler flags"
	@echo ""
	@echo "Example usage:"
	@echo "  make all"
	@echo "  sudo make install"
	@echo "  make PREFIX=/opt/local install"

# Dependencies for object files
$(BUILD_DIR)/goblins-ffi.o: goblins-ffi.h
