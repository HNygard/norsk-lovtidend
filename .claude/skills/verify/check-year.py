import json, sys
new, old = (json.load(open(p))["announcementsPerYear"] for p in sys.argv[1:3])
print("same as committed" if new[0] in old else "DIFFERENT from committed", new[0]["itemCount"], "announcements")
sys.exit(new[0] not in old)
