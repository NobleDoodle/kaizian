# Set default XCompose that is triggered with Shift + CapsLock
tee ~/.XCompose >/dev/null <<EOF
# Run kaizian-restart-xcompose to apply changes

# Include fast emoji access
include "/usr/share/kaizian/default/xcompose"

# Identification
<Multi_key> <space> <n> : "$KAIZIAN_USER_NAME"
<Multi_key> <space> <e> : "$KAIZIAN_USER_EMAIL"
EOF
