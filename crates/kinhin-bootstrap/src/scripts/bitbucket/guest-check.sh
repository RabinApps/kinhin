case "$(uname -s)" in Darwin) KINHIN_GUEST=macos ;; *) KINHIN_GUEST=linux.shell ;; esac
if [ "$KINHIN_GUEST" != '{{platform}}' ]; then
  echo "this guest is $KINHIN_GUEST but its Bitbucket runners were created with the {{platform}} label; add a matching label (for example linux) to the pool or image labels"
  exit 1
fi

