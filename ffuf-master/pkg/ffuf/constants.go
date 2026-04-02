package ffuf

import (
	"github.com/adrg/xdg"
	"path/filepath"
)

var (
	PRODUCTNAME = "ffufpro"
	PRODUCTLONG = "Fuzz Faster U Fool Pro"
	//VERSION holds the current version number
	VERSION = "2.1.0"
	//VERSION_APPENDIX holds additional version definition
	VERSION_APPENDIX = "-dev"
	CONFIGDIR        = filepath.Join(xdg.ConfigHome, PRODUCTNAME)
	HISTORYDIR       = filepath.Join(CONFIGDIR, "history")
	SCRAPERDIR       = filepath.Join(CONFIGDIR, "scraper")
	AUTOCALIBDIR     = filepath.Join(CONFIGDIR, "autocalibration")
)
