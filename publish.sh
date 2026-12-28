# puts the site online: the gh-pages branch is what GitHub Pages serves. Raise ?v= in the html files and sw.js first
set -e; cd "$(dirname "$0")"; node tools/texts.js; H=$PWD; S=$(mktemp -d)
git clone -q --depth 1 -b gh-pages https://github.com/qurati-cloud/dawami $S; cd $S
cp $H/*.html $H/style.css $H/base.js $H/app.js $H/team.js $H/texts.js $H/sw.js $H/*.webmanifest $H/icon-*.png $H/CNAME .; touch .nojekyll
git config user.name Claude; git config user.email noreply@anthropic.com; git add -A; git commit -qm "site"; git push -q origin gh-pages; git log --oneline -1
