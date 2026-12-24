package org.aimbridge.display;

public class RefreshTest {
    static void check(int target, float expected, float... modes) {
        float best = modes[0];
        for (float next : modes) if (Refresh.better(next, best, target)) best = next;
        if (best != expected) throw new AssertionError("target " + target + " result " + best);
    }
    public static void main(String[] args) {
        check(120, 120, 60, 165, 120, 144);
        check(165, 165, 120, 165, 60);
        check(165, 120, 120, 90, 60);
        check(120, 119.88f, 60, 119.88f, 165);
        check(120, 144, 165, 60, 144);
        check(0, 165, 165, 60, 120);
        check(60, 60, 165, 120, 60);
        System.out.println("Refresh mode selection: 7 checks passed");
    }
}
