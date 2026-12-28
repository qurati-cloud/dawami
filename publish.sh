# puts the site online: the gh-pages branch is what GitHub Pages serves
set -e; cd "$(dirname "$0")"; node tools/texts.js; S=$(mktemp -d)
cp *.html style.css base.js app.js team.js texts.js sw.js *.webmanifest icon-*.png CNAME $S; touch $S/.nojekyll; cd $S
git init -q -b gh-pages; git config user.name Claude; git config user.email noreply@anthropic.com; git add -A; git commit -qm site; git push -qf https://github.com/qurati-cloud/dawami gh-pages
