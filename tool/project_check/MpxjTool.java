import java.io.File;
import java.time.LocalDateTime;
import java.util.List;

import org.mpxj.*;
import org.mpxj.reader.UniversalProjectReader;
import org.mpxj.writer.FileFormat;
import org.mpxj.writer.UniversalProjectWriter;

/** Prüfwerkzeug: dump <datei> | convert <in> <out> <MSPDI|MPX> | sample <out> <MSPDI|MPX>. */
public class MpxjTool {
  public static void main(String[] a) throws Exception {
    switch (a[0]) {
      case "dump" -> dump(new UniversalProjectReader().read(a[1]));
      case "convert" -> new UniversalProjectWriter(FileFormat.valueOf(a[3])).write(new UniversalProjectReader().read(a[1]), a[2]);
      case "sample" -> new UniversalProjectWriter(FileFormat.valueOf(a[2])).write(sample(), a[1]);
      default -> throw new IllegalArgumentException(a[0]);
    }
  }

  static void dump(ProjectFile p) {
    System.out.println("PROJECT title=" + p.getProjectProperties().getProjectTitle()
        + " start=" + p.getProjectProperties().getStartDate());
    for (Resource r : p.getResources()) {
      if (r.getName() == null) continue;
      System.out.println("RES " + r.getUniqueID() + " " + r.getName());
    }
    for (Task t : p.getTasks()) {
      StringBuilder pred = new StringBuilder();
      for (Relation r : t.getPredecessors()) {
        pred.append(r.getPredecessorTask().getUniqueID()).append(r.getType()).append(' ');
      }
      StringBuilder res = new StringBuilder();
      for (ResourceAssignment ra : t.getResourceAssignments()) {
        if (ra.getResource() != null) res.append(ra.getResource().getName()).append(',');
      }
      System.out.println("TASK uid=" + t.getUniqueID() + " lvl=" + t.getOutlineLevel()
          + " name=" + t.getName() + " start=" + t.getStart() + " finish=" + t.getFinish()
          + " dur=" + t.getDuration() + " pct=" + t.getPercentageComplete()
          + " ms=" + t.getMilestone() + " prio=" + (t.getPriority() == null ? null : t.getPriority().getValue())
          + " summary=" + t.getSummary() + " pred=[" + pred.toString().trim() + "] res=[" + res + "]"
          + " notes=" + (t.getNotes() == null ? "" : t.getNotes().replace("\n", "\\n").replace("\r", "")));
    }
  }

  /** Erfundenes Beispielprojekt „Sommerfest" (keine echten Daten). */
  static ProjectFile sample() {
    ProjectFile p = new ProjectFile();
    p.getProjectProperties().setProjectTitle("Sommerfest Verein");
    p.getProjectProperties().setStartDate(LocalDateTime.of(2026, 6, 1, 8, 0));
    ProjectCalendar cal = p.addDefaultBaseCalendar();
    p.setDefaultCalendar(cal);
    Resource anna = p.addResource(); anna.setName("Anna");
    Resource ben = p.addResource(); ben.setName("Ben");
    Task fest = p.addTask(); fest.setName("Sommerfest");
    Task plan = fest.addTask(); plan.setName("Planung");
    Task budget = plan.addTask(); budget.setName("Budget festlegen");
    budget.setStart(LocalDateTime.of(2026, 6, 1, 8, 0));
    budget.setDuration(Duration.getInstance(3, TimeUnit.DAYS));
    budget.setFinish(LocalDateTime.of(2026, 6, 3, 17, 0));
    budget.setPercentageComplete(100);
    budget.setPriority(Priority.getInstance(700));
    budget.setNotes("Kassenstand prüfen\nSpenden einplanen");
    budget.addResourceAssignment(anna);
    Task ort = plan.addTask(); ort.setName("Ort buchen");
    ort.setStart(LocalDateTime.of(2026, 6, 4, 8, 0));
    ort.setDuration(Duration.getInstance(2, TimeUnit.DAYS));
    ort.setFinish(LocalDateTime.of(2026, 6, 5, 17, 0));
    ort.setPercentageComplete(50);
    ort.addPredecessor(new Relation.Builder().predecessorTask(budget).type(RelationType.FINISH_START));
    ort.addResourceAssignment(ben);
    Task durch = fest.addTask(); durch.setName("Durchführung");
    Task aufbau = durch.addTask(); aufbau.setName("Aufbau");
    aufbau.setStart(LocalDateTime.of(2026, 6, 8, 8, 0));
    aufbau.setDuration(Duration.getInstance(1, TimeUnit.DAYS));
    aufbau.setFinish(LocalDateTime.of(2026, 6, 8, 17, 0));
    aufbau.addPredecessor(new Relation.Builder().predecessorTask(ort).type(RelationType.FINISH_START));
    aufbau.addResourceAssignment(anna);
    aufbau.addResourceAssignment(ben);
    Task tag = durch.addTask(); tag.setName("Festtag");
    tag.setStart(LocalDateTime.of(2026, 6, 9, 8, 0));
    tag.setFinish(LocalDateTime.of(2026, 6, 9, 8, 0));
    tag.setDuration(Duration.getInstance(0, TimeUnit.DAYS));
    tag.setMilestone(true);
    tag.addPredecessor(new Relation.Builder().predecessorTask(aufbau).type(RelationType.START_START));
    p.updateStructure();
    return p;
  }
}
